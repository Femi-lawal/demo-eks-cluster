# When Should Karpenter Leave a Node Alone? Testing Balanced Consolidation on EKS

What should Karpenter do with a node that's mostly empty but still has three Pods running on it?

In [the previous Karpenter lab](https://dev.to/aws-builders/navigating-aws-eks-with-terraform-configuring-karpenter-for-just-in-time-node-provisioning-5g45), we scaled a workload up, waited for new nodes, then scaled it to zero so Karpenter could remove the empty nodes. This time we'll keep some work running. We'll replay the same scale-down under `WhenEmptyOrUnderutilized` and `Balanced` and check whether Karpenter replaces the node or leaves the Pods where they are.

Both runs ended with one application node and three running steady Pods. But only one run replaced the node and recreated all three. If we’d only counted nodes, we would’ve missed it.

## What are we comparing?

`WhenEmptyOrUnderutilized` can delete an occupied node if its Pods fit elsewhere, or replace it with less expensive capacity. `Balanced` also weighs how disruptive a feasible move would be relative to what it saves. Both can remove empty nodes. This is EKS 1.36 with self-managed Karpenter 1.14.4 LTS. We set each policy explicitly and don't test EKS Auto Mode defaults. [Karpenter consolidation policies](https://karpenter.sh/v1.14/concepts/disruption/#consolidation)

You can [check the results first](#check-the-results) without creating anything in AWS, or run both trials below. My live run took about 35 minutes from `terraform apply` through cleanup, not counting local setup. The EKS control plane, EC2 instances and NAT gateway can incur charges while the lab is running.

## 1. Set up the cluster and the test pool

Use the `feature/karpenter-balanced` branch of the [companion repo](https://github.com/Femi-lawal/demo-eks-cluster/tree/feature/karpenter-balanced) in a fresh checkout with its own Terraform state. You'll need AWS CLI v2, Terraform, Helm, kubectl and Bash. Git Bash works on Windows.

Create `terraform.tfvars` in the repo root. Pick an unused cluster name and the AWS Region for your lab. I ran mine in `eu-west-1`.

~~~hcl
cluster_name = "karpenter-balanced-demo"
region       = "eu-west-1"
~~~

Run `aws sts get-caller-identity` and check the account before you apply. Terraform should use the same credentials and Region you’ve chosen for the lab. Review the plan to make sure it creates a new cluster without changing existing resources.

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

Both Deployments use pause containers. They're a way to give the scheduler predictable requests, not a benchmark of application CPU use. The burst Pod goes first. It requests 4.2 vCPUs, so the `c6i.xlarge` can't fit it. The `c6a.2xlarge` can. Then three steady Pods request 750 millicores each. In **EKS → Resources → Pods**, filter to the `balanced-lab` namespace. You should see one `burst` Pod and three `steady` Pods, all Running.

<!-- REPLACE THIS LINE with the DEV image Markdown for 02-aggressive-pods-before.png -->

That screenshot shows the four Pods running. To see where they landed, check the `NODE` column in the helper output. All four should have the same node name, and the NodeClaim should show `c6a.2xlarge`. You can check both separately from the helper:

~~~bash
(
  set -e
  source scripts/karpenter-env.sh
  kubectl -n balanced-lab get pods -o wide
  kubectl get nodeclaims -l karpenter.sh/nodepool=balanced-lab
)
~~~

The subshell keeps the temporary kubeconfig from replacing your normal context.

## 3. Remove just the burst

Before we scale down, check the starting layout. Look for one Ready `c6a.2xlarge` NodeClaim and four Running lab Pods with the same `NODE` value. If `drop-burst` refuses to proceed, run `bash scripts/balanced-lab.sh status` to see what’s missing. If a Pod is Pending, check its scheduling events first. If the Pods landed on different nodes, reset the pool and seed the trial again once the old NodeClaims are gone. If that check fails, we haven’t started the scale-down yet.

~~~bash
bash scripts/balanced-lab.sh drop-burst
bash scripts/balanced-lab.sh status
~~~

The change inside the helper is `kubectl -n balanced-lab scale deployment/burst --replicas=0`. The helper runs the starting-state check before it makes that change. The three steady Pods still need 2.25 vCPUs in total. They should fit on the `c6i.xlarge`, so the smaller instance is a possible replacement.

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

The reset scales both Deployments to zero and waits for the previous test NodeClaim to disappear. Then `seed Balanced` sets `consolidationPolicy: Balanced` under `spec.disruption` and brings the workloads back. That’s the only configuration change. The Pod requests, starting instance type, eligible instance types, delay and budget all matched. AWS placed the new starting node in a different Availability Zone, so that's one difference between the runs. In the **Pods** view, note the three steady Pod names before removing the burst. These are fresh Pods for this trial. Do the same placement check before removing the burst.

<!-- REPLACE THIS LINE with the DEV image Markdown for 04-balanced-pods-before.png -->

~~~bash
bash scripts/balanced-lab.sh drop-burst
bash scripts/balanced-lab.sh status
~~~

Give the second policy the same three-minute observation window before taking its final snapshot.

~~~bash
bash scripts/balanced-lab.sh collect balanced-after
~~~

A node staying put doesn’t tell us why. In the EKS Console I could see `Consolidatable=True` on the NodeClaim. That told me it had passed the eligibility delay, not that Karpenter had approved a move. For the decision, check the controller log saved by `collect`.

~~~bash
grep -F 'consolidation score' .balanced-lab/evidence/*-balanced-after/controller.log
~~~

If you've run the lab more than once, use the snapshot path printed by the latest `collect balanced-after`. In my run, Karpenter evaluated a replacement. It estimated a savings fraction of `0.4444` and a disruption fraction of `1.0` for the test pool. Karpenter divided the savings fraction by the disruption fraction, giving a score of **0.4444**, below the **0.50** threshold. Here are the relevant fields from the controller log, rounded for readability:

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

If there’s no score line, don’t assume the policy rejected a move. Check `events.json` in the same snapshot for `Unconsolidatable` or `DisruptionBlocked` and match the event to the test node and the time of the scale-down. A scheduling constraint or unavailable replacement can keep the node in place before scoring even comes into play.

Back in **EKS → Compute**, look for the `c6a.2xlarge` after the observation window.

<!-- REPLACE THIS LINE with the DEV image Markdown for 04-balanced-compute-after.png -->

Then switch to **Resources → Pods**. In my Balanced screenshots, the three steady Pod names end in `9krf2`, `fjpfb` and `wkvz6` both before and after the scale-down. The UIDs in the two `pods.json` snapshots confirm those are the same Pods, not new Pods with similar names.

<!-- REPLACE THIS LINE with the DEV image Markdown for 04-balanced-pods-after.png -->

<a name="check-the-results"></a>

## What happened in both runs

| Policy | Starting test node | Observed node outcome | Steady Pods recreated |
| --- | --- | --- | --- |
| `WhenEmptyOrUnderutilized` | `c6a.2xlarge` | Replaced with `c6i.xlarge` | 3 of 3 |
| `Balanced` | `c6a.2xlarge` | Original `c6a.2xlarge` stayed | 0 of 3 |

If you skipped the live lab, you can check those numbers with Python 3 from the `feature/karpenter-balanced` checkout. No AWS credentials or cluster are needed. I saved the before-and-after snapshots in `evidence/karpenter-balanced.json` with aliases in place of the original NodeClaim and Pod UIDs. An alias that shows up in both snapshots of a trial means it’s the same object.

~~~bash
python3 scripts/check-balanced-evidence.py
~~~

On Windows, if you use the Python launcher, run `py -3 scripts/check-balanced-evidence.py` instead. The script compares the saved IDs. It should report **3 of 3** steady Pods recreated in the first run and **0 of 3** in the second, then check the recorded Balanced score against its threshold. It’s a way to inspect this run, not a prediction of what your cluster will do.

## 5. Clean up

Before running `terraform destroy`, save the cluster name, Region and VPC ID so you can check what’s gone afterwards. Use the same shell for the cleanup checks.

~~~bash
region=$(terraform output -raw aws_region)
cluster_name=$(terraform output -raw cluster_name)
vpc_id=$(aws eks describe-cluster --region "$region" --name "$cluster_name" \
  --query 'cluster.resourcesVpcConfig.vpcId' --output text --no-cli-pager)
~~~

Confirm these values identify your lab before you continue. Remove the comparison workloads and pool while the controller still runs so it can finish terminating its instances. Review the destroy plan before running the destroy.

~~~bash
bash scripts/balanced-lab.sh cleanup
bash scripts/delete_all.sh
terraform plan -destroy
terraform destroy
~~~

First, check the cluster by name. I got `ResourceNotFoundException` after deletion. An access error doesn’t tell you whether it’s gone.

~~~bash
aws eks describe-cluster --region "$region" --name "$cluster_name" --no-cli-pager
~~~

Then check for instances in the lab VPC that haven’t terminated. This returned `0` in my run.

~~~bash
aws ec2 describe-instances --region "$region" \
  --filters "Name=vpc-id,Values=$vpc_id" \
    'Name=instance-state-name,Values=pending,running,shutting-down,stopping,stopped' \
  --query 'length(Reservations[].Instances[])' --output text --no-cli-pager
~~~

## Conclusion

The node count tells us how much capacity is left. The NodeClaim and Pod UIDs tell us what had to move to get there. In this lab, `Balanced` kept the larger node because the estimated savings didn’t clear its threshold. Before I change policies on a real NodePool, I’d ask one question: what does recreating these Pods actually cost us? A worker that can retry a job and a service that takes minutes to warm up give different answers. I’d look at how often Karpenter replaces nodes, how many Pods it recreates and how long the new Pods take to become ready. Our pause Pods let us count churn. They don’t tell us whether a real application would drop requests.
