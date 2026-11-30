# Extras (optional, not part of the pipeline)

These were built earlier and are kept as bonus material. The main pipeline in
`.github/workflows/` does not use them, and CI does not check them.

| Folder | What it is |
|---|---|
| `homelab/` | Self-hosted GitHub runner in a Proxmox LXC container (Terraform for the container, scripts for Docker and the runner), plus a compose file that runs the same image on-prem. See `homelab/proxmox-lxc.md` |
| `dotnet/` | A minimal .NET library with xunit tests, showing the same CI pattern for a second language |

To add the on-prem target back as a pipeline stage, add a job like this to
`pipeline.yml` (after `deploy-staging`, before `deploy-prod`) and create a
`homelab` GitHub environment:

```yaml
  deploy-homelab:
    needs: [build, deploy-staging]
    runs-on: [self-hosted, homelab]
    environment: homelab
    env:
      IMAGE: ${{ needs.build.outputs.image }}
      APP_VERSION: ${{ github.sha }}
    steps:
      - uses: actions/checkout@v4
      - working-directory: extras/homelab
        run: |
          docker compose pull
          docker compose up -d --remove-orphans
      - run: scripts/smoke-test.sh http://localhost:8081 "$APP_VERSION" homelab
```

A self-hosted runner executes workflow code, so on a public repository only use
one on an isolated machine, and require approval for outside collaborators.
