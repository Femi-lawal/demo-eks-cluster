# When Should Karpenter Leave a Node Alone? Testing Balanced Consolidation on EKS

What should Karpenter do with a node that's mostly empty but still has three Pods running on it?

In [the previous Karpenter lab](https://dev.to/aws-builders/navigating-aws-eks-with-terraform-configuring-karpenter-for-just-in-time-node-provisioning-5g45), we scaled a workload up, waited for new nodes, then scaled it to zero so Karpenter could remove the empty nodes. This time we'll keep some work running. We'll replay the same scale-down under `WhenEmptyOrUnderutilized` and `Balanced` and check whether Karpenter replaces the node or leaves the Pods where they are.

## What are we comparing?

`WhenEmptyOrUnderutilized` can delete an occupied node if its Pods fit elsewhere, or replace it with less expensive capacity. `Balanced` also weighs how disruptive a feasible move would be relative to what it saves. Both can remove empty nodes. This is EKS 1.36 with self-managed Karpenter 1.14.4 LTS. We set each policy explicitly and don't test EKS Auto Mode defaults. [Karpenter consolidation policies](https://karpenter.sh/v1.14/concepts/disruption/#consolidation)

## 1. Set up the cluster and the test pool

Use the `feature/karpenter-balanced` branch of the companion repo with fresh Terraform state and a unique cluster name. You'll need AWS CLI v2, Terraform, Helm, kubectl and Bash. The control plane, EC2 instances and networking can incur charges. Check that your AWS CLI and Terraform are targeting the intended lab account and region.

~~~bash
terraform init
terraform plan
terraform apply

KARPENTER_LOG_LEVEL=debug bash scripts/deploy_karpenter.sh --controller-only
bash scripts/balanced-lab.sh setup
~~~

The system group runs Karpenter. The comparison pool is separate. Its taint and label keep the lab workloads on that pool, and its instance requirements give us two choices to compare.

~~~yaml
# From kubernetes/karpenter-balanced/nodepool.yaml
disruption:
  consolidationPolicy: WhenEmptyOrUnderutilized
  consolidateAfter: 45s
  budgets:
    - nodes: "1"
~~~

The delay is how long a node must settle before it's eligible for consideration, not a promise that replacement finishes in 45 seconds. In **EKS → Compute**, look for the two `t3a.medium` system nodes. They aren't part of the consolidation experiment.

<!-- REPLACE THIS LINE with the DEV image Markdown for 01-compute-system-baseline.png -->

## 2. Start with one large node

~~~bash
bash scripts/balanced-lab.sh seed WhenEmptyOrUnderutilized
bash scripts/balanced-lab.sh collect aggressive-before
~~~

Both Deployments use pause containers. They're a way to give the scheduler predictable requests, not a benchmark of application CPU use. The burst Pod goes first. It requests 4.2 vCPUs, so the `c6i.xlarge` can't fit it. The `c6a.2xlarge` can. Then three steady Pods request 750 millicores each. In **EKS → Resources → Pods**, look for all four Pods on the same node. The Pod view confirms the counts and status. Check the `NODE` column in the helper output to verify all four share one `c6a.2xlarge`. You can also check placement independently of the helper:

~~~bash
(
  set -e
  source scripts/karpenter-env.sh
  kubectl -n balanced-lab get pods -o wide
)
~~~

The subshell keeps the temporary kubeconfig from replacing your normal context.

<!-- REPLACE THIS LINE with the DEV image Markdown for 02-aggressive-pods-before.png -->

## 3. Remove just the burst

~~~bash
bash scripts/balanced-lab.sh drop-burst
bash scripts/balanced-lab.sh status
~~~

The helper checks that both workloads share one `c6a.2xlarge` before it scales the burst to zero. The three steady Pods still need 2.25 vCPUs in total. They should fit on the `c6i.xlarge`, so the smaller instance is a possible replacement.

Check the status again after the delay. I watched both trials for about three minutes after scaling down. In the first run, Karpenter decided to replace the node about 70 seconds after the scale-down. The **Compute** view caught both test nodes in the cluster while the smaller one was still joining.

<!-- REPLACE THIS LINE with the DEV image Markdown for 03-aggressive-compute-transition.png -->

Once the replacement is ready, compare the NodeClaim name and instance type with the starting snapshot. One application node before and one after doesn't necessarily mean it's the same node.

~~~bash
bash scripts/balanced-lab.sh collect aggressive-after
~~~

In my final snapshot, `c6i.xlarge` was the only app node. All three steady Pods were running again, but each had a new UID. That tells us they were recreated, not that they were uninterrupted.

<!-- REPLACE THIS LINE with the DEV image Markdown for 03-aggressive-compute-after.png -->

## 4. Replay with Balanced

~~~bash
bash scripts/balanced-lab.sh reset
bash scripts/balanced-lab.sh seed Balanced
bash scripts/balanced-lab.sh collect balanced-before
~~~

The reset scales both Deployments to zero and waits for the previous test NodeClaim to disappear. In the second trial, the Pod requests, starting instance type, eligible instance types, delay and budget all matched. AWS placed the new starting node in a different Availability Zone, so that's one difference between the runs. In the **Pods** view, note the three steady Pod names before removing the burst. These are fresh Pods for this trial.

<!-- REPLACE THIS LINE with the DEV image Markdown for 04-balanced-pods-before.png -->

~~~bash
bash scripts/balanced-lab.sh drop-burst
bash scripts/balanced-lab.sh status
~~~

Give the second policy the same three-minute observation window before taking its final snapshot.

~~~bash
bash scripts/balanced-lab.sh collect balanced-after
~~~

The console shows node and Pod state. To find out why a node stayed, check the controller log saved by `collect`. In this run, Karpenter evaluated a replacement. It estimated a savings fraction of `0.4444` and a disruption fraction of `1.0` for the test pool. Karpenter divided the savings fraction by the disruption fraction, giving a score of **0.4444**, below the **0.50** threshold. Here are the relevant fields from the controller log, rounded for readability:

~~~json
{
  "decision": "replace",
  "savings_fraction": 0.4444,
  "disruption_fraction": 1,
  "score": 0.4444,
  "threshold": 0.5,
  "approved": false
}
~~~

The fractions are relative to this NodePool, not the entire cluster or bill. The original NodeClaim and all three steady Pod UIDs stayed the same. [Karpenter scoring and events](https://karpenter.sh/v1.14/concepts/disruption/#balanced-consolidation)

A node can stay put for other reasons, such as a scheduling constraint or a lack of capacity. If you don't see a scoring decision, check why the candidate was blocked before drawing the same conclusion.

Back in **EKS → Compute**, look for the `c6a.2xlarge` after the observation window.

<!-- REPLACE THIS LINE with the DEV image Markdown for 04-balanced-compute-after.png -->

Then switch to **Resources → Pods** and compare the three steady Pod names with the before view. The before-and-after UIDs in the CLI snapshots are the stronger check.

<!-- REPLACE THIS LINE with the DEV image Markdown for 04-balanced-pods-after.png -->

| Policy | Starting test node | Observed node outcome | Steady Pods recreated |
| --- | --- | --- | --- |
| `WhenEmptyOrUnderutilized` | `c6a.2xlarge` | Replaced with `c6i.xlarge` | 3 of 3 |
| `Balanced` | `c6a.2xlarge` | Original `c6a.2xlarge` stayed | 0 of 3 |

## 5. Clean up

Remove the comparison workloads and pool while the controller still runs so it can finish terminating its instances. Review the destroy plan before running the destroy.

~~~bash
bash scripts/balanced-lab.sh cleanup
bash scripts/delete_all.sh
terraform plan -destroy
terraform destroy
~~~

Check that the dedicated EKS cluster and its lab EC2 capacity are gone. Don't count an access error as a successful deletion.

## Conclusion

Both trials ended with one application node and three running steady Pods. In one trial, Karpenter replaced the node and recreated all three Pods. In the other, `Balanced` passed on the same instance-type change because the estimated savings didn't clear its threshold. If we'd only counted nodes, we'd have missed the whole difference.
