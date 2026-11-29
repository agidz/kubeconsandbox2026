# Pixel Agents sandbox prototype

## Run in the sandbox

With the `agents` profile or later, build and publish the image to the running sandbox's Harbor registry.

```bash
experiments/pixel-agents/build-image.sh
experiments/pixel-agents/publish-image.sh
```

Set `PIXEL_AGENTS_IMAGE` in `config.env` to the image reference printed by the publish command. Publish the repository revision to the Git source used by Argo, then rerun bootstrap to pass the image reference to the root Application. Argo deploys the viewer at `https://pixel-agents.<base-domain>`. Anyone who can reach the gateway can watch the office.

Envoy terminates TLS and forwards the WebSocket connection. The pod talks directly to Jaeger's internal Service and does not mount a Kubernetes API token. The Harbor project allows anonymous pulls of the viewer image.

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
