# Module 8 — Run and inspect a sandboxed agent

kagent describes agents and their models. Agent Substrate runs the agent process in a gVisor sandbox and tracks each session as an actor. Substrate snapshots idle actors so the worker can serve other sessions, then restores the snapshot when a new message arrives. Network and identity controls still apply when a runtime resumes.

## Actor lifecycle and inference boundary

```mermaid
flowchart TD
    Config["kagent agent and ModelConfig"] --> Actor["Active gVisor actor"]
    Actor -->|Idle| Snapshot["Substrate saves actor snapshot"]
    Snapshot -->|New message resumes session| Actor
    Actor -->|Inference request| Egress["Substrate egress gateway"]
    Egress -->|Short-lived actor JWT| Router{"Agent Router validates actor JWT"}
    Router -->|Valid| Model["Configured model provider"]
    Router -->|Missing or invalid| Deny["401 Unauthorized"]
```

## Lab 8.1 — Inspect agent configuration

```bash
kubectl -n kagent get harness,agenttemplates,agents,modelconfigs
kubectl -n kagent get modelconfig default -o yaml | yq '.spec'
kubectl get workerpools -A
```

The ModelConfig requests `actorJwt` injection by the egress gateway. Agent Router validates the evidence that the call came from a live actor session.

## Lab 8.2 — Watch an actor idle and resume

```bash
scripts/lab.sh ask hello-substrate - "In one sentence, what is gVisor?"
scripts/lab.sh actors | tail -5
```

Observe a suspended session. Continue a session in the kagent UI and check that the snapshot version advances. Grafana reports resume and suspend latency. The original measurements were around 250 ms and 150 ms at p95.

## Lab 8.3 — Call inference without an actor JWT

```bash
kubectl -n agent-router run probe --rm -i --restart=Never --image=docker.io/alpine/k8s:1.37.0 --command -- \
  curl -s -o /dev/null -w '%{http_code}\n' -H 'content-type: application/json' \
  -d '{"model":"sandbox-stub","max_tokens":5,"messages":[{"role":"user","content":"hi"}]}' \
  http://agent-router.envoy-gateway-system.svc.cluster.local/anthropic/v1/messages
kubectl -n agent-router get securitypolicy require-actor-jwt -o yaml | yq '.spec.jwt'
```

Expect 401 and identify the issuer configured in the policy.

## Lab 8.4 — Locate provider credentials and the network boundary

```bash
kubectl -n kagent get secrets
kubectl -n agent-router get externalsecret anthropic-apikey -o yaml | yq '.spec.data'
kubectl -n ate-system get networkpolicy atenet-egress-in-cluster-only -o yaml | yq '.spec'
```

The Anthropic key is seeded in OpenBao and synchronized near Agent Router. The agent namespace does not receive it. The egress policy restricts the gateway to in-cluster destinations even if kagent lists an upstream hostname. Verify with `make verify LAYER=3`.

## Lab 8.5 — Trace a deterministic model call

```bash
scripts/lab.sh ask mcp-agent-stub alice "echo hello"
kubectl -n agent-router logs deploy/model-stub --tail=3
```

Read which actor sent the call and which tools were offered. Compare with “add 2 and 3” and “show the environment.” Explain what identity and network access an agent runtime has even if its code misbehaves.

## Lab 8.6 — Watch agent activity in Pixel Agents

This optional lab uses the Pixel Agents viewer. Open `https://pixel-agents.localtest.me/` after the default bootstrap. If your instructor disabled the cluster viewer, you can run it locally using the setup guide. Swap in your configured base domain if needed. [Pixel Agents setup](../../experiments/pixel-agents/README.md)

1. Keep the office open alongside [kagent](https://kagent.localtest.me/). Sign into kagent with your sandbox account, open `hello-substrate`, and send “In one sentence, what is gVisor?” Watch **Agent 1** for the model-call animation after the response.
2. With the `delegation` profile, repeat the “echo hello” request from Lab 8.5. Watch **Agent 2**, which represents `mcp-agent-stub`, for model activity and the delegated `everything__echo` call.
3. In [Jaeger](https://jaeger.localtest.me/), find the chat trace under `kagent-controller` and the echo trace under `delegation-proxy`. Match the model name on the Agent Router span and the tool name on the delegation span to what appeared in the office. [Trace walkthrough](05-observability.md#lab-52--compare-spans-in-the-same-trace)

The office replays completed spans. A character can look idle while its agent is generating a response. Compare the brief animation with the span duration in Jaeger, then explain which view can tell you how long the model call took.

See [inference gateway selection](../adr/007-agent-router-over-agentgateway.md), [identity material](../adr/010-substrate-ca-pools-job.md), and [egress policy](../adr/013-agent-egress-only-via-agent-router.md).
