# Traefik server checkout and rollout

The requested approach keeps server files private, exercises both Catapp routes
before cleanup and updates the controller in place. The alternative of replacing
the stack loses Swarm rollback history. With host ports, stop-first can briefly
interrupt a single manager. Publishing and actual rollouts are separate decisions.

1. In swarm_traefik, move defaults to templates. Preserve private inputs and
   certificate state. Keep site-specific operations outside the repository.
2. Build the Bash wizard and in-place updates on those templates. Keep optional
   dashboard access behind TLS and a Swarm secret. Check rendered routes,
   convergence, operator confirmation, targeted cleanup and rollback failures.
3. Document and test both topologies, including stale shell overrides. Live
   acceptance requires a manager, public DNS and the operator's browser.
   Restore from private backups for local configuration issues. Swarm restores the
   preceding service definition for failed updates.

Execution recommendation based on the session's tool model catalog, 2026-12-08,
is GPT-6.2-sol high for cross-file Bash, Git recovery and Swarm checks.
GPT-6.2-astra high is viable at higher cost. The host identifies the executor
as GPT-6 and does not expose its precise variant or effort. Local isolation,
review and checks bound the risk. No production deployment is part of testing.

## Status on 2026-12-08

The templates, wizard and update commands are implemented. Offline rendering
passed with Docker CLI 27 and 29. Disposable tests exercised both TLS modes,
setup and cleanup, Swarm rollback states and a failed HTTPS check. The real
Catapp root and Traefik ping responded in separate isolated containers.

Live acceptance remains with the operator. On a new deployment, open both
Catapp URLs, verify any dashboard sign-in and confirm cleanup. On an existing
deployment, check a real application before and after the chosen release
change. Inspect service tasks and verify the image matches the local pin.
No live deployment or public URL verification has been performed.
