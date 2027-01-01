# Releasing changes safely

My first pipeline ran `terraform apply -auto-approve` on every push to `main`, using keys copied into GitHub's secrets. This is what I'd do instead. It isn't set up in this repository, because there's no AWS account behind it.

1. **A pull request makes a plan.** The plan is posted for a person to read. It uses a role that can look but not change.
2. **Somebody approves it.** A GitHub environment called `production` waits for a named reviewer.
3. **The same plan is applied.** Save the plan to a file and apply that file. Planning again at this point could do something nobody has read.
4. **No stored keys.** GitHub proves who it is to AWS with OIDC and gets access for an hour. The role trusts this repository and the `production` environment only.

Two things to look for in any plan:

- **`must be replaced`** next to a database means it will be deleted and made again. `deletion_protection` is there to stop that, but read for it anyway.
- **A change you didn't make.** Somebody has edited something by hand in the console. Find out why before you undo it.

## Locking

The state file is locked while somebody is using it, so two changes can't run at once. The first attempt used a DynamoDB table for that. OpenTofu can now keep the lock in the same bucket, so there's one less thing to run.
