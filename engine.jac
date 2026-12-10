"""One simulation cycle, shared by the CLI and the web endpoint.

`run_cycle` builds the graph and returns a flattened `SimResult`. Nothing here
renders: `main.jac` prints it, the client draws it. Same arithmetic either way.
"""

include models;
include verifier;
include arbiter;
include playbook;

# Imported, never `include`d: `include` would copy the by-llm declarations from
# agents.jac into this module alongside the walkers from walkers.jac, and that
# co-location is exactly what corrupts byLLM's IR parameter table.
import from agents { describe, is_mock, begin_run, AGENT_WARNINGS }
import from walkers { Seed, Blue, Red }

import from copy { deepcopy }

# ---------------------------------------------------------------------------
# State propagation. Each branch owns a full, independently mutated copy.
# ---------------------------------------------------------------------------

def apply_effect(s: CompanyState, e: MoveEffect) -> CompanyState {
    n = deepcopy(s);
    n.cash += e.cash_delta;
    n.monthly_burn += e.burn_delta;
    n.mrr += e.mrr_delta;
    n.growth_rate += e.growth_delta;
    n.headcount += e.headcount_delta;
    return n;
}

walker Brancher {
    has moves: list[ProposedMove];
    has parent_state: CompanyState;
    has cfg: Config;
    has depth: int;
    has prefix: str;
    has created: list[Branch] = [];

    can from_decision with Decision entry {
        self.spawn_children(here);
    }

    can from_branch with Branch entry {
        self.spawn_children(here);
    }

    def spawn_children(parent: Decision | Branch) -> None {
        i = 1;
        for m in self.moves {
            eff = build_effect(m, self.parent_state, self.cfg);
            child = Branch(
                bid=f"{self.prefix}{i}",
                move=m.title,
                state=apply_effect(self.parent_state, eff),
                effect=eff,
                rationale=m.rationale,
                depth=self.depth
            );
            parent +>: leads_to() :+> child;
            child +>: derives_from() :+> parent;
            self.created.append(child);
            i += 1;
        }
    }
}

def attach_attacks(b: Branch, claims: list[AttackClaim]) -> None {
    for c in claims {
        b +>: attacks() :+> Attack(
            claim=c.claim, severity=c.severity, targets_check=c.targets_check
        );
    }
}

# Wrapped so Blue and Red can be handed to `flow` and genuinely run in parallel.
# They are independent by construction: Red attacks the situation, not Blue's
# output, so neither waits on the other.
# Spawned on ambient `root`, not on the Decision node: a graph node is not
# sendable across a concurrency boundary (E1308), and neither agent reads the
# graph -- they only need the rendered context string.
def run_blue(ctx: str, req: str, depth: int) -> list[ProposedMove] {
    return (root spawn Blue(context=ctx, request=req, depth=depth)).moves;
}

def run_red(ctx: str, req: str, depth: int) -> list[AttackClaim] {
    return (root spawn Red(context=ctx, request=req, depth=depth)).attacks;
}

def sev_str(s: Severity) -> str {
    if s == Severity.HIGH {
        return "HIGH";
    }
    if s == Severity.MEDIUM {
        return "MEDIUM";
    }
    return "LOW";
}

# ---------------------------------------------------------------------------
# Graph -> wire projection
# ---------------------------------------------------------------------------

def build_view(b: Branch) -> BranchView {
    ev: list[EvidenceView] = [];
    for e in [b ->:verified_by:->][?:Evidence] {
        ev.append(EvidenceView(check=e.check, value=e.value, passed=e.passed, detail=e.detail));
    }
    at: list[AttackView] = [];
    for a in [b ->:attacks:->][?:Attack] {
        at.append(AttackView(
            claim=a.claim,
            severity=sev_str(a.severity),
            targets_check=a.targets_check,
            mitigated=a.mitigated,
            evaluated=a.evaluated
        ));
    }
    kids: list[BranchView] = [];
    for k in [b ->:leads_to:->][?:Branch] {
        kids.append(build_view(k));
    }
    return BranchView(
        bid=b.bid,
        move=b.move,
        module=b.effect.module,
        depth=b.depth,
        alive=b.alive,
        kill_reason=b.kill_reason,
        runway_months=runway_months(b.state),
        cash_out=cash_out_iso(b.state),
        milestone_date=b.state.milestone_date,
        cash=b.state.cash,
        monthly_burn=b.state.monthly_burn,
        mrr=b.state.mrr,
        headcount=b.state.headcount,
        evidence=ev,
        attacks=at,
        provenance=b.effect.provenance,
        rationale=b.rationale,
        children=kids
    );
}

# ---------------------------------------------------------------------------
# The cycle
# ---------------------------------------------------------------------------

def run_cycle(baseline: CompanyState, question: str, cfg: Config) -> SimResult {
    begin_run();
    seeder = root spawn Seed(question=question);
    decision = seeder.decision;

    # Depth 1 -- Blue and Red concurrently.
    ctx = describe(baseline);
    t_blue = flow run_blue(ctx, question, 0);
    t_red = flow run_red(ctx, question, 0);
    moves = wait t_blue;
    claims = wait t_red;

    brancher = decision spawn Brancher(
        moves=moves, parent_state=baseline, cfg=cfg, depth=1, prefix="B"
    );
    for b in brancher.created {
        attach_attacks(b, claims);
    }
    decision spawn Verifier(cfg=cfg);

    # Depth 2 -- only from survivors, and only while under the cap.
    if MAX_BRANCH_DEPTH >= 2 {
        # Red attacks the situation, not a specific move, so it runs ONCE for the
        # whole depth rather than once per surviving branch. On a free-tier quota
        # that is the difference between a run completing and a run degrading.
        # Blue is likewise hoisted: one call for the depth, and each follow-on
        # move is then applied to each survivor's OWN state, so the branches
        # still diverge arithmetically. Cost per run: 4 model calls, not 4+N.
        # Render the context to a string first: a CompanyState is not sendable
        # across a concurrency boundary (E1308).
        base_ctx = describe(baseline);
        t_r2 = flow run_red(base_ctx, question, 1);
        t_b2 = flow run_blue(base_ctx, question, 1);
        sub_claims = wait t_r2;
        sub_moves = wait t_b2;
        for parent in brancher.created {
            if not parent.alive {
                continue;
            }

            sub = parent spawn Brancher(
                moves=sub_moves,
                parent_state=parent.state,
                cfg=cfg,
                depth=2,
                prefix=f"{parent.bid}."
            );
            for c in sub.created {
                attach_attacks(c, sub_claims);
            }
        }
        decision spawn Verifier(cfg=cfg);
    }

    arb = decision spawn Arbiter(baseline=baseline);
    ranked = rank(arb.scores);

    tree: list[BranchView] = [];
    for b in [decision ->:leads_to:->][?:Branch] {
        tree.append(build_view(b));
    }
    move_titles: list[str] = [];
    for m in moves {
        move_titles.append(m.title);
    }
    # Depth-1 claims as raised, before any branch-specific verdict.
    claim_views: list[AttackView] = [];
    for c in claims {
        claim_views.append(AttackView(
            claim=c.claim,
            severity=sev_str(c.severity),
            targets_check=c.targets_check,
            mitigated=False,
            evaluated=False
        ));
    }
    cites: list[str] = [];
    if len(ranked) > 0 {
        cites = ranked[0].citations;
    }

    return SimResult(
        question=question,
        module=decision.module,
        mock=is_mock(),
        baseline=baseline,
        baseline_runway=runway_months(baseline),
        baseline_cash_out=cash_out_iso(baseline),
        moves=move_titles,
        attacks=claim_views,
        tree=tree,
        scores=ranked,
        recommendation=recommendation_text(ranked),
        citations=cites,
        warnings=list(AGENT_WARNINGS)
    );
}
