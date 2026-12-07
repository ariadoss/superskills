- Base-branch rule: when the local base branch is behind its upstream (the
  current branch already holds commits the local base lacks), compare against
  the upstream ref, for example `origin/main`, not the stale local branch, and
  diff from `git merge-base <upstream> HEAD`. A stale local base pulls other
  people's already-merged commits into the review. Name the ref you used in the
  closing range line.
