"""Deterministic verifier: check registry + every check function.

Contains zero LLM calls, by design. Every number a score ever sees is produced
in this file, from operator-supplied inputs. Adding a module means appending an
entry to CHECKS -- the engine below never changes.
"""

include models;

import from datetime { date, timedelta }

glob DAYS_PER_MONTH: float = 30.44;
glob INFINITE_RUNWAY: float = 999.0;

# ---------------------------------------------------------------------------
# Pure arithmetic helpers
# ---------------------------------------------------------------------------

def net_burn(s: CompanyState) -> float {
    return s.monthly_burn - s.mrr;
}

def runway_months(s: CompanyState) -> float {
    nb = net_burn(s);
    if nb <= 0.0 {
        return INFINITE_RUNWAY;
    }
    m = s.cash / nb;
    # Clamp before any date arithmetic: 999 months is ~83 years, and anything
    # past that overflows date.max once converted to a cash-out date.
    if m > INFINITE_RUNWAY {
        return INFINITE_RUNWAY;
    }
    return m;
}

def add_months(iso: str, months: float) -> str {
    try {
        d = date.fromisoformat(iso);
        return (d + timedelta(days=months * DAYS_PER_MONTH)).isoformat();
    } except (ValueError, OverflowError) {
        # A date past year 9999 is not a real answer; say so rather than crash.
        return "9999-12-31";
    }
}

def days_between(a_iso: str, b_iso: str) -> float {
    a = date.fromisoformat(a_iso);
    b = date.fromisoformat(b_iso);
    return float((b - a).days);
}

def cash_out_iso(s: CompanyState) -> str {
    return add_months(s.as_of, runway_months(s));
}

def num(ctx: CheckContext, key: str, fallback: float) -> float {
    return ctx.effect.nums.get(key, fallback);
}

def dt(ctx: CheckContext, key: str, fallback: str) -> str {
    return ctx.effect.dates.get(key, fallback);
}

# ---------------------------------------------------------------------------
# Module: runway (the spine -- runs against every branch, whatever its module)
# ---------------------------------------------------------------------------

def cash_out_date(ctx: CheckContext) -> CheckResult {
    m = runway_months(ctx.state);
    if m >= INFINITE_RUNWAY {
        return CheckResult(
            name="cash_out_date", value=m, passed=True,
            detail="net burn <= 0; company is default-alive"
        );
    }
    return CheckResult(
        name="cash_out_date",
        value=m,
        passed=m >= ctx.cfg.min_runway_months,
        detail=f"{m:.1f} mo runway, cash out {cash_out_iso(ctx.state)} (floor {ctx.cfg.min_runway_months:.0f} mo)"
    );
}

def milestone_before_cash_out(ctx: CheckContext) -> CheckResult {
    co = cash_out_iso(ctx.state);
    margin = days_between(ctx.state.milestone_date, co);
    return CheckResult(
        name="milestone_before_cash_out",
        value=margin,
        passed=margin > 0.0,
        detail=f"milestone '{ctx.state.milestone}' {ctx.state.milestone_date} vs cash out {co} => {margin:.0f} d margin"
    );
}

def latest_raise_start(ctx: CheckContext) -> CheckResult {
    co = cash_out_iso(ctx.state);
    latest = add_months(co, 0.0 - ctx.cfg.fundraise_months);
    slack = days_between(ctx.state.as_of, latest);
    return CheckResult(
        name="latest_raise_start",
        value=slack,
        passed=slack >= 0.0,
        detail=f"must start raise by {latest} ({ctx.cfg.fundraise_months:.0f} mo process); {slack:.0f} d of slack"
    );
}

def dilution_at_current_metrics(ctx: CheckContext) -> CheckResult {
    post = ctx.cfg.target_post_money;
    if post <= 0.0 {
        return CheckResult(name="dilution_at_current_metrics", value=0.0, passed=False,
                           detail="target post-money not configured");
    }
    pct = (ctx.cfg.target_raise / post) * 100.0;
    return CheckResult(
        name="dilution_at_current_metrics",
        value=pct,
        passed=pct <= ctx.cfg.max_dilution_pct,
        detail=f"raise {ctx.cfg.target_raise:,.0f} on {post:,.0f} post => {pct:.1f}% (ceiling {ctx.cfg.max_dilution_pct:.0f}%)"
    );
}

# ---------------------------------------------------------------------------
# Module: hiring
# ---------------------------------------------------------------------------

def fully_loaded_cost(ctx: CheckContext) -> CheckResult {
    base = num(ctx, "base_salary_monthly", 0.0);
    hires = num(ctx, "hires", 0.0);
    loaded = base * hires * ctx.cfg.burden_multiplier;
    prior_nb = net_burn(ctx.state) - ctx.effect.burn_delta;
    ceiling = ctx.cfg.max_new_burn_ratio * prior_nb;
    return CheckResult(
        name="fully_loaded_cost",
        value=loaded,
        passed=loaded <= ceiling,
        detail=f"{hires:.0f} x {base:,.0f} x {ctx.cfg.burden_multiplier} burden = {loaded:,.0f}/mo vs ceiling {ceiling:,.0f}/mo"
    );
}

def ramp_vs_need(ctx: CheckContext) -> CheckResult {
    lead = num(ctx, "time_to_hire_months", 0.0) + num(ctx, "ramp_months", 0.0);
    needed_by = dt(ctx, "needed_by", ctx.state.milestone_date);
    available = days_between(ctx.state.as_of, needed_by) / DAYS_PER_MONTH;
    slack = available - lead;
    return CheckResult(
        name="ramp_vs_need",
        value=slack,
        passed=slack >= 0.0,
        detail=f"{lead:.1f} mo to hire+ramp vs {available:.1f} mo until {needed_by} => {slack:.1f} mo slack"
    );
}

def post_hire_cash_out(ctx: CheckContext) -> CheckResult {
    m = runway_months(ctx.state);
    return CheckResult(
        name="post_hire_cash_out",
        value=m,
        passed=m >= ctx.cfg.min_runway_months,
        detail=f"post-hire burn {net_burn(ctx.state):,.0f}/mo => {m:.1f} mo, cash out {cash_out_iso(ctx.state)}"
    );
}

def revenue_per_head(ctx: CheckContext) -> CheckResult {
    if ctx.state.headcount <= 0 {
        return CheckResult(name="revenue_per_head", value=0.0, passed=False, detail="headcount is zero");
    }
    rph = ctx.state.mrr / float(ctx.state.headcount);
    return CheckResult(
        name="revenue_per_head",
        value=rph,
        passed=rph >= ctx.cfg.revenue_per_head_floor,
        detail=f"{ctx.state.mrr:,.0f} MRR / {ctx.state.headcount} heads = {rph:,.0f} (floor {ctx.cfg.revenue_per_head_floor:,.0f})"
    );
}

# ---------------------------------------------------------------------------
# Module: launch
# ---------------------------------------------------------------------------

def infra_cost_vs_budget(ctx: CheckContext) -> CheckResult {
    cost = num(ctx, "infra_monthly_cost", 0.0);
    budget = num(ctx, "infra_monthly_budget", 0.0);
    headroom = budget - cost;
    return CheckResult(
        name="infra_cost_vs_budget",
        value=headroom,
        passed=headroom >= 0.0,
        detail=f"projected {cost:,.0f}/mo vs budget {budget:,.0f}/mo => {headroom:,.0f} headroom"
    );
}

def dependency_critical_path(ctx: CheckContext) -> CheckResult {
    launch = dt(ctx, "launch_date", ctx.state.milestone_date);
    dep = dt(ctx, "latest_dependency", ctx.state.as_of);
    slack = days_between(dep, launch);
    return CheckResult(
        name="dependency_critical_path",
        value=slack,
        passed=slack >= 0.0,
        detail=f"last dependency {dep} vs launch {launch} => {slack:.0f} d slack"
    );
}

def support_capacity(ctx: CheckContext) -> CheckResult {
    tickets = num(ctx, "projected_monthly_tickets", 0.0);
    heads = num(ctx, "support_headcount", 0.0);
    capacity = heads * ctx.cfg.tickets_per_support_head;
    spare = capacity - tickets;
    return CheckResult(
        name="support_capacity",
        value=spare,
        passed=spare >= 0.0,
        detail=f"{tickets:,.0f} tickets/mo vs {heads:.0f} heads x {ctx.cfg.tickets_per_support_head:.0f} = {capacity:,.0f}"
    );
}

def launch_inside_runway(ctx: CheckContext) -> CheckResult {
    launch = dt(ctx, "launch_date", ctx.state.milestone_date);
    co = cash_out_iso(ctx.state);
    margin = days_between(launch, co);
    return CheckResult(
        name="launch_inside_runway",
        value=margin,
        passed=margin > 0.0,
        detail=f"launch {launch} vs cash out {co} => {margin:.0f} d margin"
    );
}

# ---------------------------------------------------------------------------
# The registry. This is the pluggable surface: add a module by adding a key.
# ---------------------------------------------------------------------------

glob CHECKS: dict[str, list] = {
    "runway": [
        cash_out_date,
        milestone_before_cash_out,
        latest_raise_start,
        dilution_at_current_metrics
    ],
    "hiring": [
        fully_loaded_cost,
        ramp_vs_need,
        post_hire_cash_out,
        revenue_per_head
    ],
    "launch": [
        infra_cost_vs_budget,
        dependency_critical_path,
        support_capacity,
        launch_inside_runway
    ]
};

def checks_for(module: str) -> list {
    spine = CHECKS.get(SPINE_MODULE, []);
    if module == SPINE_MODULE {
        return spine;
    }
    return spine + CHECKS.get(module, []);
}

def run_checks(module: str, ctx: CheckContext) -> list[CheckResult] {
    out: list[CheckResult] = [];
    for fn in checks_for(module) {
        out.append(fn(ctx));
    }
    return out;
}

# ---------------------------------------------------------------------------
# Verifier walker -- attaches Evidence, kills branches that fail arithmetic
# ---------------------------------------------------------------------------

walker Verifier {
    has cfg: Config;
    has checked: int = 0;
    has killed: int = 0;

    can start with Decision entry {
        visit [->:leads_to:->][?:Branch];
    }

    can verify with Branch entry {
        # Idempotent: a later pass over the tree must not re-check, or
        # branches accumulate duplicate Evidence.
        if here.verified {
            visit [->:leads_to:->][?:Branch];
            return;
        }
        here.verified = True;
        ctx = CheckContext(state=here.state, cfg=self.cfg, effect=here.effect);

        # A move with no operator playbook entry has no trustworthy arithmetic
        # behind it, so it cannot be scored. Refusing to guess is the point.
        if not here.effect.modelled {
            here.alive = False;
            here.kill_reason = f"unmodelled move '{here.effect.kind}': no operator playbook entry, so no verifiable arithmetic";
            self.killed += 1;
            visit [->:leads_to:->][?:Branch];
            return;
        }

        results = run_checks(here.effect.module, ctx);
        failed: list[str] = [];
        for r in results {
            here +>: verified_by() :+> Evidence(
                check=r.name, value=r.value, passed=r.passed, detail=r.detail
            );
            if not r.passed {
                failed.append(r.name);
            }
        }
        self.checked += 1;

        if len(failed) > 0 {
            here.alive = False;
            here.kill_reason = f"failed {', '.join(failed)}";
            self.killed += 1;
        }
        visit [->:leads_to:->][?:Branch];
    }
}
