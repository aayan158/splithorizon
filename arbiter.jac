"""Arbiter: scores surviving branches and recommends one.

Emits a decomposition, never a single confidence number. Each component is
traceable to an Evidence node the Verifier produced.
"""

include models;
include verifier;

# An attack counts as mitigated only when the branch carries a *passing*
# Evidence node for the check the attack targets. Deterministic: the model's
# severity label never enters this decision.
def settle_attacks(b: Branch) -> int {
    passing: list[str] = [];
    ran: list[str] = [];
    for e in [b ->:verified_by:->][?:Evidence] {
        ran.append(e.check);
        if e.passed {
            passing.append(e.check);
        }
    }
    unmitigated = 0;
    for a in [b ->:attacks:->][?:Attack] {
        # A check that never ran for this module proves nothing either way.
        # Counting it as unmitigated would penalise a branch for a check that
        # was never applicable to it.
        a.evaluated = a.targets_check in ran;
        a.mitigated = a.targets_check in passing;
        if a.evaluated and not a.mitigated {
            unmitigated += 1;
        }
    }
    return unmitigated;
}

def score_branch(b: Branch, baseline: CompanyState) -> BranchScore {
    survival = runway_months(b.state);
    co = cash_out_iso(b.state);
    hit = days_between(b.state.milestone_date, co) > 0.0;
    unmit = settle_attacks(b);
    cost_delta = net_burn(b.state) - net_burn(baseline);

    cites: list[str] = [];
    for e in [b ->:verified_by:->][?:Evidence] {
        if e.check in ["cash_out_date", "milestone_before_cash_out", "latest_raise_start"] {
            cites.append(f"{e.check}: {e.detail}");
        }
    }

    return BranchScore(
        bid=b.bid,
        move=b.move,
        depth=b.depth,
        survival_months=survival,
        milestone_hit=hit,
        unmitigated_attacks=unmit,
        cost_delta=cost_delta,
        citations=cites
    );
}

walker Arbiter {
    has baseline: CompanyState;
    has scores: list[BranchScore] = [];

    can start with Decision entry {
        visit [->:leads_to:->][?:Branch];
    }

    can judge with Branch entry {
        if here.alive {
            self.scores.append(score_branch(here, self.baseline));
        } else {
            # Dead branches still get their attacks settled, so the printed
            # tree can show what Red landed on them.
            settle_attacks(here);
        }
        visit [->:leads_to:->][?:Branch];
    }
}

# Deterministic ordering: milestone first, then fewest unmitigated attacks,
# then longest survival, then cheapest. No weighted composite, no percentage.
def rank(scores: list[BranchScore]) -> list[BranchScore] {
    keyed: list = [];
    i = 0;
    for s in scores {
        milestone_key = 0 if s.milestone_hit else 1;
        keyed.append((milestone_key, s.unmitigated_attacks, 0.0 - s.survival_months, s.cost_delta, i));
        i += 1;
    }
    ordered: list[BranchScore] = [];
    for k in sorted(keyed) {
        ordered.append(scores[k[4]]);
    }
    return ordered;
}

def recommendation_text(ranked: list[BranchScore]) -> str {
    if len(ranked) == 0 {
        return "No branch survived verification. Every proposed move failed deterministic arithmetic; the decision as posed has no viable path in this model.";
    }
    top = ranked[0];
    months = "no cash-out inside the horizon" if top.survival_months >= INFINITE_RUNWAY else f"{top.survival_months:.1f} months of runway";
    milestone = "lands before cash-out" if top.milestone_hit else "does NOT land before cash-out";
    return f"Recommend [{top.bid}] {top.move} -- {months}; milestone {milestone}; {top.unmitigated_attacks} unmitigated attack(s); monthly net burn delta {top.cost_delta:+,.0f}.";
}
