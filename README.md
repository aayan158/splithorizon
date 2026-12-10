# SplitHorizon

**A decision simulator for startups, written in [Jac](https://www.jac-lang.org).**

Give it your company's numbers and a decision you are weighing. SplitHorizon branches the future into concrete moves, runs plain arithmetic against every branch, kills the ones that fail, and hands back a **date**: when the money runs out under each surviving plan, and whether your milestone lands before it does.

It does not give advice. It gives you a cash out date with the math attached.

> *We have 10 months of runway and a Series A to raise by March. Do we hire three senior engineers now, ship the enterprise tier, or cut burn and extend?*
>
> SplitHorizon answers with a ranked branch tree, every number traced to where it came from.

Submitted to **JacHacks 2026** in San Francisco. See the [Devpost page](https://devpost.com/software/splithorizon). Built for **Jac 0.34.1**.

## Highlights

* **Branching futures.** Every decision fans out into candidate moves, and each move can branch again, up to two levels deep.
* **Arithmetic, not opinions.** Twelve deterministic checks decide which branches live. A branch that runs out of cash before its milestone is dead, full stop.
* **Adversarial by design.** A Blue agent proposes moves while a Red agent attacks the situation in parallel. Every attack names the check that settles it.
* **Every number has a source.** Each figure on screen is tagged as something you said, a default we assumed, or a value we computed.
* **Two front ends, one engine.** An interactive web dashboard and a terminal report both render the exact same result.
* **Works offline.** Mock mode is the default, so the full demo runs with no network and no API key.

## Quick start

### Web dashboard

```bash
jac install              # one time, pulls React and Vite
jac start main.jac       # then open http://localhost:8000
```

Describe your situation in your own words, adjust your numbers, and press **Run simulation**. Your request is classified into a module, Blue proposes moves, and the whole tree is derived again. Try dropping cash to `400000` and watch every branch die.

`jac start` always serves on port **8000** and ignores `--port`.

### Terminal

```bash
jac run main.jac
```

Same cycle, same arithmetic, printed as a report.

### Live mode

By default every model call is served from a fixture. To use a real model instead:

```bash
jac install byllm                 # one time, pulls litellm
export GROQ_API_KEY=...           # free key from console.groq.com
export SPLITHORIZON_LIVE=1
jac start main.jac
```

The default model is `groq/llama-3.3-70b-versatile`. Set `SPLITHORIZON_MODEL` to any name litellm supports to switch providers, including local models through Ollama.

Only an explicit `SPLITHORIZON_LIVE=1` turns on the network. An API key sitting in your shell profile will never flip it on by accident.

## How it works

### The cycle

```
Seed  →  Blue ‖ Red  →  Brancher  →  Verifier  →  (repeat to depth 2)  →  Arbiter
```

1. **Seed** reads the company state and the question, and classifies it into a module.
2. **Blue** proposes moves. **Red** raises attacks against the situation. They run concurrently with Jac's `flow` and `wait`, since neither depends on the other.
3. **Brancher** applies each move to a fresh copy of the company state.
4. **Verifier** runs the checks for that module and records the results as evidence on the branch.
5. The process repeats on surviving branches until the depth cap.
6. **Arbiter** settles each attack against the evidence and ranks what is left.

### The one rule

**The model proposes, the code computes.** No number that reaches a score ever originates from a model.

| Source | Meaning | Shown as |
|:--|:--|:--|
| `user` | You stated it, and the model must quote the exact words it came from | green chip with the quote |
| `operator` | You did not state it, so a sensible default filled the gap | grey chip, marked *assumed* |
| computed | Derived by a formula in code | the numbers themselves |

The model may say *"hires = 4, quoted from 'hire 4 AEs'"*. It may not say that four hires cost 58,500 a month. That figure is `hires × salary × burden_multiplier`, computed in [`playbook.jac`](playbook.jac). Any figure reported without a quote is dropped, because a number nobody can trace is indistinguishable from an invented one.

### Modules and checks

Every decision runs the **runway** checks. Hiring and launch decisions add their own on top.

| Module | Checks |
|:--|:--|
| **runway** | cash out date, milestone before cash out, latest raise start, dilution at current metrics |
| **hiring** | fully loaded cost, ramp versus need, post hire cash out, revenue per head |
| **launch** | infrastructure cost versus budget, dependency critical path, support capacity, launch inside runway |

### Scoring

The Arbiter returns a breakdown, never a confidence percentage:

```
branch    survival  milestone  unmitig   burn delta  move
B3.2       16.4 mo       True        1      -35,000  Narrow the launch to one paid pilot
B2         11.2 mo       True        1      -10,000  Ship the enterprise tier
```

Ranking is deterministic: milestone hit first, then fewest unmitigated attacks, then longest survival, then lowest cost.

Each attack ends in one of three states:

* **Mitigated:** the targeted check ran and passed.
* **Unmitigated:** the targeted check ran and failed. This is the only state that counts against a branch.
* **Not applicable:** the targeted check never ran for that branch's module, so it proves nothing either way.

## Project layout

| Path | Contents |
|:--|:--|
| [`main.jac`](main.jac) | Terminal rendering and the web client mount |
| [`engine.jac`](engine.jac) | `run_cycle`, the Brancher, the depth cap, and the graph to wire projection |
| [`endpoints.sv.jac`](endpoints.sv.jac) | `RunSimulation`, the single public walker |
| [`llm_defs.jac`](llm_defs.jac) | The `by llm()` declarations, kept in isolation |
| [`agents.jac`](agents.jac) | Seed, Blue and Red logic plus mock dispatch |
| [`walkers.jac`](walkers.jac) | Seed, Blue and Red walkers |
| [`playbook.jac`](playbook.jac) | Move formulas and the provenance resolver |
| [`verifier.jac`](verifier.jac) | The check registry and all twelve checks |
| [`arbiter.jac`](arbiter.jac) | Scoring and the ranked recommendation |
| [`models.jac`](models.jac) | Value types, graph nodes and edges, wire types, constants |
| [`components/`](components) | The dashboard, in client side Jac that compiles to React |
| [`styles/global.css`](styles/global.css) | Design tokens for light and dark themes |
| [`fixtures/`](fixtures) | The demo company and canned agent responses |

## Adding a module

The check registry in [`verifier.jac`](verifier.jac) is the extension point. A check is any function shaped `(CheckContext) -> CheckResult`, and adding a module means adding a key. The engine never changes.

```jac
glob CHECKS: dict[str, list] = {
    "runway": [...],
    "hiring": [...],
    "launch": [...],
    "pricing": [my_new_check]   # this is the whole integration
};
```

Every check returns a name, a value, a pass flag and a detail string, never a bare boolean. Those results become `Evidence` nodes on the branch, which is exactly what the Arbiter cites.

## Design notes

A few places where idiomatic Jac shaped the code:

* **`CompanyState` is an `obj`, not a `node`.** Every branch carries its own mutated copy, and deep copying a Jac node recurses forever through its graph anchor. Copying wants value semantics.
* **`by llm()` attaches to functions, not walker abilities.** The return type drives the output schema, and walker abilities cannot declare one. Blue and Red are walkers that *call* `by llm()` functions.
* **Severity is a label, not a magnitude.** Red returns `LOW`, `MEDIUM` or `HIGH`, which only orders the display and never enters arithmetic.
* **Blue and Red spawn on `root`.** A graph node cannot cross a concurrency boundary, and neither agent needs the graph, only a rendered context string.
* **`llm_defs.jac` contains nothing but model declarations.** Placing them alongside walkers corrupts byLLM's parameter table and every call fails with an `IndexError` that looks like a provider fault. The same reason explains why other modules `import` rather than `include` it.
* **`endpoints.sv.jac` imports selectively.** An `include` would publish around fifty internal functions as endpoints. Exactly one walker belongs on the wire.

## Troubleshooting

**`address already in use`:** a previous server still holds the port. Run `pkill -f "jac start"`.

**Environment variables seem ignored:** use `export` rather than an inline `VAR=1 jac start`. The server runs as a subprocess and inline assignments do not reliably reach it.

**`litellm is required`:** live mode needs `jac install byllm`. Mock mode never touches the model and is unaffected.

**`preferred native but did not lower` on stderr:** harmless compiler output. Append `2>/dev/null` to silence it.

## Limitations

SplitHorizon is a prototype. There is no authentication, no persistence beyond the in memory graph, no deployment config and no real data ingestion. Each run adds a fresh subtree to the server graph and reads only its own, so results stay correct, but memory grows for the life of the process. Restart the server to reset.
