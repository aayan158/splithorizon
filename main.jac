"""SplitHorizon entry point.

    jac run main.jac      # CLI, canned agents, no network
    jac start main.jac    # web dashboard at localhost:8000

Mock mode is the default. Export SPLITHORIZON_LIVE=1 to call a real model.

Cycle: Seed -> (Blue || Red) -> Brancher -> Verifier -> recurse to depth cap -> Arbiter.
The cycle itself lives in engine.jac; this file renders it for the terminal and
mounts the client for the browser.
"""

include models;
include verifier;
include engine;
include endpoints;

import from endpoints { RunSimulation }

# ---------------------------------------------------------------------------
# Terminal rendering
# ---------------------------------------------------------------------------

def print_branch(b: BranchView, indent: str) -> None {
    status = "ALIVE" if b.alive else "DEAD";
    print(f"{indent}[{b.bid}] {b.move}");
    print(f"{indent}      status: {status}   runway: {b.runway_months:.1f} mo   cash out: {b.cash_out}");

    if not b.alive {
        print(f"{indent}      killed: {b.kill_reason}");
    }

    passed_n = 0;
    for e in b.evidence {
        if e.passed {
            passed_n += 1;
        } else {
            print(f"{indent}      FAIL {e.check}: {e.detail}");
        }
    }
    if len(b.evidence) > 0 {
        print(f"{indent}      pass {passed_n}/{len(b.evidence)} checks");
    }

    for a in b.attacks {
        if not a.evaluated {
            flag = "unevaluated";
        } elif a.mitigated {
            flag = "mitigated  ";
        } else {
            flag = "UNMITIGATED";
        }
        print(f"{indent}      red [{a.severity:<6}] {flag} -> {a.targets_check}");
        print(f"{indent}          {a.claim}");
    }

    for kid in b.children {
        print_branch(kid, indent + "    ");
    }
}

def hr(title: str) -> None {
    print("");
    print(f"=== {title} " + "=" * max(0, 66 - len(title)));
}

def render(r: SimResult) -> None {
    mode = "MOCK (no network)" if r.mock else "LIVE";
    hr("SplitHorizon");
    print(f"mode: {mode}   branch depth cap: {MAX_BRANCH_DEPTH}");
    print("");
    print(describe(r.baseline));

    if len(r.warnings) > 0 {
        hr("Degraded");
        for w in r.warnings {
            print(f"  ! {w}");
        }
    }

    hr("Decision");
    print(f"module: {r.module}");
    print(f"question: {r.question}");

    hr("Branch tree");
    for b in r.tree {
        print_branch(b, "");
        print("");
    }

    hr("Score decomposition");
    print(f"{'branch':<8}{'survival':>10}{'milestone':>11}{'unmitig':>9}{'burn delta':>13}  move");
    for s in r.scores {
        surv = "inf" if s.survival_months >= INFINITE_RUNWAY else f"{s.survival_months:.1f} mo";
        print(f"{s.bid:<8}{surv:>10}{str(s.milestone_hit):>11}{s.unmitigated_attacks:>9}{s.cost_delta:>+13,.0f}  {s.move}");
    }

    hr("Recommendation");
    print(r.recommendation);
    if len(r.citations) > 0 {
        print("");
        print("cited evidence:");
        for c in r.citations {
            print(f"  - {c}");
        }
    }
    print("");
}

with entry:__main__ {
    render(run_cycle(fixture_company(), fixture_question(), Config()));
}

# ---------------------------------------------------------------------------
# Client mount. The dashboard lives in components/ because a `sv import` inside
# this entry module's own cl block would not register the endpoint.
# ---------------------------------------------------------------------------

cl {
    import ".styles.global.css";
    import from .components.Dashboard { Dashboard }

    def:pub app -> JsxElement {
        return <Dashboard/>;
    }
}
