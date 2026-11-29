import { execFile } from 'node:child_process';
import { setTimeout as delay } from 'node:timers/promises';
import { promisify } from 'node:util';
import { createAgentState } from './agentState.js';
import type { AgentStateStore } from './agentStateStore.js';

interface Span {
  spanID: string;
  processID: string;
  operationName: string;
  startTime: number;
  tags: { key: string; value: unknown }[];
}

interface Trace {
  traceID: string;
  spans: Span[];
  processes: Record<string, { serviceName: string }>;
}

const run = promisify(execFile);
const tag = (span: Span, key: string) => span.tags.find((item) => item.key === key)?.value;
const roster = ['hello-substrate', 'mcp-agent-stub'];
const windowMs = 120_000;

interface TraceSource {
  jaeger?: string;
  kubectl?: string;
  context: string;
}

export function observeSandbox(store: AgentStateStore, source: TraceSource) {
  const agents = new Map(roster.map((name) => {
    const id = store.nextAgentId.current++;
    const agent = createAgentState({
      id, directoryName: name, sessionId: name, projectDir: '', jsonlFile: '',
      isExternal: true, hooksOnly: true,
    });
    store.set(id, agent);
    store.broadcast({ type: 'agentCreated', id, directoryName: name, isExternal: true });
    return [name, agent];
  }));
  const abort = new AbortController();
  const seen = new Map<string, number>();
  const queues = new Map<number, Promise<void>>();
  const since = Date.now();
  const endpoint = '/api/v1/namespaces/monitoring/services/http:jaeger:16686/proxy/api/traces';

  async function animate(agent: ReturnType<typeof createAgentState>, toolId: string, status: string) {
    if (abort.signal.aborted) return;
    const { id } = agent;
    agent.turnActive = true;
    agent.activeToolIds.add(toolId);
    agent.activeToolStatuses.set(toolId, status);
    store.broadcast({ type: 'agentStatus', id, status: 'active' });
    store.broadcast({ type: 'agentToolStart', id, toolId, status });
    await delay(1400, undefined, { signal: abort.signal }).catch(() => undefined);
    agent.activeToolIds.delete(toolId);
    agent.activeToolStatuses.delete(toolId);
    agent.turnActive = false;
    store.broadcast({ type: 'agentToolDone', id, toolId });
    store.broadcast({ type: 'agentToolsClear', id });
    store.broadcast({ type: 'agentStatus', id, status: 'waiting' });
  }

  async function readTraces(query: URLSearchParams): Promise<{ data: Trace[] }> {
    if (source.jaeger) {
      const response = await fetch(new URL(`/api/traces?${query}`, source.jaeger), {
        signal: AbortSignal.any([abort.signal, AbortSignal.timeout(8000)]),
      });
      if (!response.ok) throw new Error(`Jaeger HTTP ${response.status}`);
      return await response.json() as { data: Trace[] };
    }

    if (!source.kubectl) throw new Error('Missing Jaeger query source');
    const { stdout } = await run(source.kubectl, [
      '--context', source.context, '--request-timeout=8s', 'get', '--raw', `${endpoint}?${query}`,
    ], { maxBuffer: 16 * 1024 * 1024, signal: abort.signal });
    return JSON.parse(stdout) as { data: Trace[] };
  }

  async function poll() {
    while (!abort.signal.aborted) {
      try {
        const now = Date.now();
        const cutoff = Math.max(since, now - windowMs);
        for (const [id, timestamp] of seen) {
          if (timestamp < cutoff) seen.delete(id);
        }
        const query = new URLSearchParams({
          service: 'kagent-controller', start: String(cutoff * 1000), end: String(now * 1000), limit: '100',
        });
        const { data } = await readTraces(query);
        const events = (data ?? []).flatMap((trace) => {
          const request = trace.spans.find((span) => span.operationName === 'POST /agents/');
          const path = request && tag(request, 'url.path');
          const agent = typeof path === 'string' && path.startsWith('/agents/kagent/')
            ? agents.get(path.slice('/agents/kagent/'.length)) : undefined;
          // Browser chat uses SendStreamingMessage, whose URL carries no agent name.
          // The agent runtime identifies itself on the invoke_agent span.
          const runtime = trace.spans.find((span) =>
            tag(span, 'gen_ai.operation.name') === 'invoke_agent' &&
            agents.has(trace.processes[span.processID]?.serviceName),
          );
          const observedAgent = agent ?? (runtime && agents.get(trace.processes[runtime.processID].serviceName));
          if (!observedAgent) return [];
          return trace.spans.flatMap((span) => {
            const model = tag(span, 'gen_ai.request.model');
            const tool = tag(span, 'gen_ai.tool.name');
            const status = span.operationName.startsWith('chat ') && typeof model === 'string'
              ? `Model call · ${model}`
              : span.operationName.startsWith('delegate tools/call ') && typeof tool === 'string'
                ? `Delegated tool · ${tool}` : undefined;
            if (!status) return [];
            return [{ agent: observedAgent, id: `${trace.traceID}:${span.spanID}`, time: span.startTime / 1000, status }];
          });
        }).sort((a, b) => a.time - b.time);
        for (const event of events) {
          if (event.time < cutoff || seen.has(event.id)) continue;
          seen.set(event.id, event.time);
          const next = (queues.get(event.agent.id) ?? Promise.resolve())
            .then(() => animate(event.agent, event.id, event.status));
          queues.set(event.agent.id, next);
        }
      } catch {
        if (!abort.signal.aborted) console.warn('[Sandbox] Jaeger query failed; retrying.');
      }
      await delay(2000, undefined, { signal: abort.signal }).catch(() => undefined);
    }
  }

  void poll();
  return () => abort.abort();
}
