# Paste the Karpenter article into DEV

Use the first heading of [the draft](karpenter-balanced-devto.md) as the DEV title. Paste the rest into the Markdown body of an unpublished DEV draft. Use the EKS series and AWS Community Builders organization if desired. The companion repo link in Step 1 points to the lab branch, which includes `evidence/karpenter-balanced.json` and `scripts/check-balanced-evidence.py` for the evidence-only check.

Upload just the images below from the redacted local Console pack. Replace the entire matching HTML comment with DEV's image Markdown, keeping the explanatory paragraph that accompanies it. Use the suggested alt text. Other screenshots in the pack are backups or optional detail and aren't additional upload requirements.

| Step | Screenshot filename | Suggested alt text |
| --- | --- | --- |
| 1 | `01-compute-system-baseline.png` | EKS Compute shows two Ready system-group nodes before the test workload runs |
| 2 | `02-aggressive-pods-before.png` | Four Running Pods in the test namespace, one burst and three steady |
| 3 | `03-aggressive-compute-transition.png` | EKS Compute shows both the original c6a.2xlarge and the new c6i.xlarge during replacement |
| 3 | `03-aggressive-compute-after.png` | The c6i.xlarge replacement is Ready and is the only node managed by the test NodePool |
| 4 | `04-balanced-pods-before.png` | The three steady Pods and one burst Pod at the start of the Balanced trial |
| 4 | `04-balanced-compute-after.png` | EKS Compute shows the original c6a.2xlarge still Ready after the Balanced trial |
| 4 | `04-balanced-pods-after.png` | The same three steady Pod names are still Running after the Balanced trial |

Use the filename to find each marker. Verify the AWS Community Builders and series settings in preview before publishing.
