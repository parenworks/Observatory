# Fluxion Observatory

**A live operations simulator built with [Fluxion](https://github.com/parenworks/Fluxion).**

Author: Glenn Thompson

## Screenshot

![Observatory showing simulated traffic, health and per-service controls](images/overview.png)

The responsive dashboard includes:

- **System overview** — shows a rolling minute of simulated request traffic, peak rate, health score, service counts and expandable alerts.
- **Service Monitor** — a table of five simulated services (API Gateway, Worker Pool, Database, SSE Broker, Report Renderer) showing per-service health status, latency, error rate, and Restart/Start action buttons.
- **Resources** — real-time progress bars for CPU Load, Memory, Queue Depth, Request Rate, and SSE Connections.
- **Capacity Planner** — change incoming requests, workers or target CPU and Lattice recomputes the load per worker, recommended staffing and estimated queue delay.
- **Alert Thresholds** — a settings form for CPU, Queue, and Latency warning/critical thresholds that take effect immediately.
- **Activity Feed** — a scrolling event log showing timestamped system events such as service state changes and elevated latency warnings.
- **Simulate Deployment** — briefly increases load and degrades services before recovery.

All updates arrive via Server-Sent Events with no page reloads and no client-side JavaScript application code.

## What is this?

Fluxion Observatory demonstrates reactive cells, computed values, server push, DOM morphing, CLOS components, `data-*` actions and per-session settings with zero application JavaScript. The chart uses server-rendered SVG. No external font or chart service is required.

The SSE connection count comes from the running Fluxion server. The service metrics and traffic are simulated, not measurements of your machine. The simulation seeds 31 samples at startup, then updates every two seconds.

> A Common Lisp reactive control panel where the server owns the world, Lattice computes the state, and the browser just reflects it.

## How it works

Observatory is a single-page application where **all state lives on the server** in Common Lisp. There is no client-side state and no application JavaScript.

### Architecture

```text
┌─────────────────────────────────────────────────┐
│                   Browser                       │
│  EventSource(/sse) ◄── SSE patches ──┐         │
│  DOM morphing applies patches        │         │
│  data-* attrs ──► POST /action/...   │         │
└──────────────────────────────────────┼─────────┘
                                       │
┌──────────────────────────────────────┼─────────┐
│               Fluxion Server         │         │
│                                      │         │
│  ┌──────────┐    ┌────────────┐      │         │
│  │Simulation│───►│World State │      │         │
│  │  Thread   │    │(CLOS objs) │      │         │
│  │ tick/2s   │    └─────┬──────┘      │         │
│  └──────────┘          │             │         │
│                        ▼             │         │
│  ┌─────────────────────────────┐     │         │
│  │   CLOS Components (×7)      │     │         │
│  │   render → HTML strings     ├─────┘         │
│  └──────────┬──────────────────┘               │
│             │                                   │
│  ┌──────────▼──────────────────┐               │
│  │  Lattice (Cells layer)      │               │
│  │  cells, computed, propagators│               │
│  └─────────────────────────────┘               │
└─────────────────────────────────────────────────┘
```

1. **Simulation thread** — A background thread ticks every 2 seconds, mutating a shared `world` object (service statuses, CPU/memory metrics, queue depths). This is plain CLOS — no framework magic.

2. **Components** — Each dashboard panel is a CLOS class inheriting from `fluxion.components:component`. Components implement a `render` method that reads from the world and returns an HTML string. Fluxion manages component identity, dirty tracking, and patch generation.

3. **SSE push** — Observatory snapshots connected sessions, releases the session lock, then checks the four live panels. Fluxion skips unchanged markup. Planner and settings inputs are not re-rendered on a timer.

4. **Actions** — Buttons and inputs use `data-on-click`, `data-on-change`, and `data-on-input` attributes. Clicks POST to `/action/{component-id}/{action-name}`, which Fluxion routes to the matching `defaction` method on the component. The action mutates state and returns patch events.

5. **Lattice** — The Capacity Planner uses Fluxion's reactive cell layer directly. Editable fields are backed by `make-cell`, derived values by `make-computed`. Changing an input recomputes its dependents.

6. **Sessions** — Each browser gets its own component instances (created by registered factories). Alert thresholds are per-session, so two browsers can have different warning levels. Fluxion manages session cookies, CSRF tokens, and idle expiry.

## Dashboard Panels

### 1. System Status Header

Traffic history, overall status, health score, active alerts and last update time. Expand the alert count to inspect active conditions.

### 2. Service Monitor

A table of simulated services (API Gateway, Worker Pool, Database, SSE Broker, Report Renderer) with live status, latency, and error rates updated by the background tick. Action buttons trigger restart sequences that flow through `:restarting` → `:healthy` with visible UI patching.

### 3. Resource Metrics

HTML/CSS progress bars for CPU load, memory usage, queue depth, open SSE connections and request rate. The bar colours use fixed utilisation thresholds; the alert list uses your session settings.

### 4. Capacity Planner

Edit requests/sec, worker count or target CPU. The three derived metrics update independently of the shared simulation.

### 5. Alert Threshold Settings

Server-side form with live validation. Change a threshold and alerts update immediately via the next tick. DOM morphing preserves cursor position and focus while the rest of the page updates around it.

### 6. Activity Feed

A scrolling event log. Service state changes, threshold edits, restarts, and deployments all append entries. Updated every tick via SSE patch.

### 7. Transaction Demo

The button changes several simulated metrics under the world lock. The action response immediately refreshes traffic, health, resources, services and activity. It does not deploy software.

## Fluxion Features Demonstrated

| Fluxion Feature | Where in Observatory |
| --- | --- |
| Server-side state | All service/metric/alert state lives in CL |
| SSE push | Background tick pushes patches to all sessions |
| CLOS components | Each panel is a `fluxion.components:component` subclass |
| `data-*` actions | Buttons and inputs trigger server-side `defaction` methods |
| DOM morphing | Tables, bars, and badges update without losing focus |
| Reactive cells | Capacity Planner inputs backed by `make-cell` |
| Computed cells | Per-worker rate, recommended workers, queue delay |
| Multi-panel responses | Deployment and service controls return the affected panels |
| Sessions | Each browser gets its own thresholds and component instances |
| Validation | Threshold form uses server-side range validation |

## Quick Start

### From the REPL

```lisp
(ql:quickload :observatory)
(observatory:start :port 5222)
;; Open http://localhost:5222
```

### Standalone binary

```sh
make clean && make   # builds ./observatory via SBCL
./observatory        # listens on $PORT or 5222
```

### Development mode (no binary)

```sh
make run-dev         # loads and starts in SBCL, port 5222
```

## Server Backend

Observatory runs on either **Hunchentoot** (default) or **Woo**:

```lisp
(observatory:start :port 5222 :server :hunchentoot)  ; thread per connection
(observatory:start :port 5222 :server :woo)           ; async via libev, higher concurrency
```

Both backends support SSE streaming. Hunchentoot blocks one thread per SSE connection; Woo uses its async event loop. For local development either works fine. For higher connection counts, prefer Woo (requires `libev` installed on the system).

The standalone binary defaults to Hunchentoot. Override with the `PORT` environment variable:

```sh
PORT=8080 ./observatory
```

## Dependencies

- [Fluxion](https://github.com/parenworks/Fluxion) — the reactive web framework this app showcases
- SBCL (tested), should work on CCL and ECL
- Woo backend requires `libev` (`libev-dev` on Debian/Ubuntu, `libev` on Arch)

## Licence

MIT
