"""Turning a proposed move into a state delta.

This is the seam that keeps rule #1 intact under real input.

  The model supplies INPUTS, quoted from the user's own text.
  This file supplies FORMULAS, written by us.

A model may transcribe "4 AEs at 140k" into hires=4, base_salary_monthly=11667.
It may not decide that 4 hires costs 58,500/month -- that is
`hires * salary * burden_multiplier`, computed here, in code.

Anything the user did not state falls back to a Config default and is tagged
`operator`, so an assumption is never displayed as something the founder said.
"""

include models;

def _num(m: ProposedMove, key: str) -> float | None {
    for p in m.params {
        # A figure with no quote is one the model could not source. Drop it
        # rather than let an unattributable number into the arithmetic.
        if p.key == key and p.quote.strip() != "" {
            return p.value;
        }
    }
    return None;
}

def _quote(m: ProposedMove, key: str) -> str {
    for p in m.params {
        if p.key == key {
            return p.quote;
        }
    }
    for d in m.dates {
        if d.key == key {
            return d.quote;
        }
    }
    return "";
}

def _date(m: ProposedMove, key: str) -> str | None {
    for d in m.dates {
        if d.key == key and d.quote.strip() != "" {
            return d.value;
        }
    }
    return None;
}

obj Resolved {
    has nums: dict[str, float] = {};
    has dates: dict[str, str] = {};
    has prov: list[Provenance] = [];
}

def resolve_num(r: Resolved, m: ProposedMove, key: str, fallback: float) -> float {
    v = _num(m, key);
    if v is None {
        r.nums[key] = fallback;
        r.prov.append(Provenance(key=key, source="operator", quote=""));
        return fallback;
    }
    r.nums[key] = v;
    r.prov.append(Provenance(key=key, source="user", quote=_quote(m, key)));
    return v;
}

def resolve_date(r: Resolved, m: ProposedMove, key: str, fallback: str) -> str {
    v = _date(m, key);
    if v is None {
        r.dates[key] = fallback;
        r.prov.append(Provenance(key=key, source="operator", quote=""));
        return fallback;
    }
    r.dates[key] = v;
    r.prov.append(Provenance(key=key, source="user", quote=_quote(m, key)));
    return v;
}

# ---------------------------------------------------------------------------
# Per-module formulas. Adding a module means adding a branch here and a check
# list in verifier.jac -- the engine between them never changes.
# ---------------------------------------------------------------------------

def build_effect(m: ProposedMove, s: CompanyState, cfg: Config) -> MoveEffect {
    r = Resolved();
    mod = m.module if m.module in ["runway", "hiring", "launch"] else SPINE_MODULE;

    if mod == "hiring" {
        hires = resolve_num(r, m, "hires", 1.0);
        salary = resolve_num(r, m, "base_salary_monthly", cfg.default_salary_monthly);
        resolve_num(r, m, "time_to_hire_months", cfg.default_time_to_hire_months);
        resolve_num(r, m, "ramp_months", cfg.default_ramp_months);
        resolve_date(r, m, "needed_by", s.milestone_date);
        return MoveEffect(
            kind=m.playbook_kind if m.playbook_kind != "" else "hiring_move",
            module="hiring",
            label=m.title,
            burn_delta=hires * salary * cfg.burden_multiplier,
            headcount_delta=int(hires),
            nums=r.nums,
            dates=r.dates,
            provenance=r.prov
        );
    }

    if mod == "launch" {
        infra = resolve_num(r, m, "infra_monthly_cost", 0.0);
        new_mrr = resolve_num(r, m, "expected_new_mrr", 0.0);
        resolve_num(r, m, "infra_monthly_budget", cfg.default_infra_budget);
        resolve_num(r, m, "projected_monthly_tickets", 0.0);
        resolve_num(r, m, "support_headcount", cfg.default_support_headcount);
        resolve_date(r, m, "launch_date", s.milestone_date);
        resolve_date(r, m, "latest_dependency", s.as_of);
        return MoveEffect(
            kind=m.playbook_kind if m.playbook_kind != "" else "launch_move",
            module="launch",
            label=m.title,
            burn_delta=infra,
            mrr_delta=new_mrr,
            nums=r.nums,
            dates=r.dates,
            provenance=r.prov
        );
    }

    # runway: cost cuts and cash in.
    cut = resolve_num(r, m, "burn_cut_monthly", 0.0);
    raise_amt = resolve_num(r, m, "raise_amount", 0.0);
    heads_cut = resolve_num(r, m, "headcount_reduction", 0.0);
    return MoveEffect(
        kind=m.playbook_kind if m.playbook_kind != "" else "runway_move",
        module="runway",
        label=m.title,
        cash_delta=raise_amt,
        burn_delta=0.0 - cut,
        headcount_delta=0 - int(heads_cut),
        nums=r.nums,
        dates=r.dates,
        provenance=r.prov
    );
}
