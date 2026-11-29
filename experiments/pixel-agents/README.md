# Pixel Agents sandbox prototype

## Run in the sandbox

Run `make bootstrap` from a revision available to Argo. With the `agents` profile or later, bootstrap builds Pixel Agents, publishes the image to Harbor, and passes its digest to the root Application. Open `https://pixel-agents.<base-domain>` when the Application is healthy. Anyone who can reach the gateway can watch the office.

To supply an existing Harbor image, set `PIXEL_AGENTS_IMAGE` to its digest reference. The bootstrap image step then skips the build and publish.

Envoy terminates TLS and forwards the WebSocket connection. The pod talks directly to Jaeger's internal Service and does not mount a Kubernetes API token. The Harbor project allows anonymous pulls of the viewer image.

## Disable or tear down

For a viewer enabled through the root Application, set `PIXEL_AGENTS_ENABLED=0` and rerun bootstrap from the revision containing this chart. Argo removes the viewer Application and its Deployment, Service, HTTPRoute, and NetworkPolicy. The Harbor image remains available for re-enabling the viewer. A standalone preview Application is managed separately.

`make teardown` removes the kind cluster, including the in-cluster viewer and Harbor. It retains local viewer build files under `.state/pixel-agents/`. Stop a localhost viewer with Ctrl+C in its launcher terminal. The existing full-state teardown, `scripts/teardown.sh --all`, removes those build files along with the rest of `.state/`. Docker images built on the host remain in Docker's image store.

## Run on localhost

Run the office against an existing sandbox from the repository root.

```bash
experiments/pixel-agents/launch.sh
```

The launcher requires Node.js 20 or later, npm, Python 3, Git, the sandbox's pinned `bin/kubectl` and `bin/yq`, and access to the Jaeger service proxy in the `monitoring` namespace. It checks out and builds Pixel Agents v1.6.0 under `.state/pixel-agents/`. Open [the local office](http://127.0.0.1:3100/) and leave the launcher running. Ctrl+C stops the office. Set `PIXEL_AGENTS_PORT` or `KUBE_CONTEXT` to override the defaults.

From a second terminal, try these course requests. The Alice example uses the sandbox's demo login and delegation setup.

```bash
scripts/lab.sh ask hello-substrate - "In one sentence, what is gVisor?"
scripts/lab.sh ask mcp-agent-stub alice "echo hello"
```

Agent 1 represents `hello-substrate`, and Agent 2 represents `mcp-agent-stub`. It polls Jaeger for completed kagent traces from the browser chat and A2A clients, then briefly animates model and delegated tool calls. It starts at launch time with a two-minute polling window. The animations replay observed activity after spans arrive and use a fixed display duration. Agent and model or tool names are the only trace attributes used for display. The office listens on loopback with the browser terminal disabled. The launcher uses the existing kubeconfig for Jaeger queries.

See the [sandbox observability lab](../../docs/course/05-observability.md) for the underlying traces and the [upstream release](https://github.com/pixel-agents-hq/pixel-agents/releases/tag/v1.6.0) for the office UI.
