# production branch

Written only by `bin/deploy` (on main). Argo CD syncs this branch into the cluster, so it is
exactly what is live. Do not edit or push here by hand: deploy from main, or roll back with
`bin/deploy rollback SHA` / Actions → Deploy → Run workflow.
