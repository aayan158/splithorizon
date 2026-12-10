"""The `by llm()` layer: Seed, Blue, Red.

The model supplies prose, a module, and figures it can QUOTE from the founder's
own request. It never originates a number: an unquoted figure is dropped, a
missing one falls back to a Config default, and every formula lives in
playbook.jac and verifier.jac.

Mock is the default; SPLITHORIZON_LIVE=1 routes to a real model.
"""

include models;
include verifier;
include fixtures.seed_company;
include fixtures.mock_responses;

import from os { getenv }

glob PARAM_KEYS: str = "hires, base_salary_monthly, time_to_hire_months, ramp_months, "
    + "infra_monthly_cost, expected_new_mrr, projected_monthly_tickets, support_headcount, "
    + "infra_monthly_budget, burn_cut_monthly, raise_amount, headcount_reduction";
glob DATE_KEYS: str = "needed_by, launch_date, latest_dependency";

# Warnings raised during the current cycle. Reset by `begin_run`.
glob AGENT_WARNINGS: list[str] = [];

def begin_run() -> None {
    AGENT_WARNINGS.clear();
}

# Mock is the default and live mode is explicit opt-in, deliberately.
#
# Two things make any implicit rule dangerous here. `jac start` runs the
# endpoint module as a subprocess, so an inline `VAR=1 jac start` does not
# reliably reach it; and inferring live mode from the presence of an API key
# means anything exported in a shell profile silently flips the app onto the
# network, which fails with a 500 if byllm was never installed.
#
# So: nothing but SPLITHORIZON_LIVE=1 turns the model on.
def is_mock() -> bool {
    return getenv("SPLITHORIZON_LIVE", "0") != "1";
}

# Live agent calls degrade to the fixture rather than taking the whole run down.
# Free-tier quotas are tight and a full cycle makes several calls, so a 429
# mid-run is expected rather than exceptional -- and byLLM surfaces an empty
# provider response as `list index out of range`, which reads like a code bug.
def note_failure(agent: str, exc: Exception) -> None {
    msg = str(exc);
    if "RateLimit" in msg or "429" in msg or "quota" in msg.lower() {
        reason = "rate limited";
    } elif "index out of range" in msg {
        reason = "empty response (usually rate limiting)";
    } elif "Authentication" in msg or "API key" in msg {
        reason = "bad or missing API key";
    } else {
        reason = msg[:90];
    }
    AGENT_WARNINGS.append(f"{agent} fell back to fixture: {reason}");
}

import from llm_defs { llm_classify, llm_blue, llm_red }

# ---------------------------------------------------------------------------
# Mock-aware dispatch. Mock mode never reaches the model.
# ---------------------------------------------------------------------------

def agent_classify(question: str, modules: str) -> str {
    if is_mock() {
        return mock_classify(question);
    }
    try {
        return llm_classify(question, modules);
    } except Exception as exc {
        note_failure("Classifier", exc);
        return mock_classify(question);
    }
}

def agent_blue(context: str, request: str, depth: int) -> list[ProposedMove] {
    if is_mock() {
        return mock_blue(context, depth);
    }
    try {
        return llm_blue(context, request, ", ".join(CHECKS.keys()), PARAM_KEYS, DATE_KEYS);
    } except Exception as exc {
        note_failure("Blue", exc);
        return mock_blue(context, depth);
    }
}

def agent_red(context: str, request: str, depth: int) -> list[AttackClaim] {
    if is_mock() {
        return mock_red(context, depth);
    }
    try {
        return llm_red(context, request, check_names());
    } except Exception as exc {
        note_failure("Red", exc);
        return mock_red(context, depth);
    }
}

# ---------------------------------------------------------------------------
# Context rendering: code formats the numbers, the model only reads them.
# ---------------------------------------------------------------------------

def describe(s: CompanyState) -> str {
    return f"""As of {s.as_of}: cash {s.cash:,.0f}, monthly burn {s.monthly_burn:,.0f}, MRR {s.mrr:,.0f},
month-over-month growth {s.growth_rate * 100.0:.1f}%, headcount {s.headcount}.
Milestone: {s.milestone}, targeted for {s.milestone_date}.""";
}

def check_names() -> str {
    names: list[str] = [];
    for (mod, fns) in CHECKS.items() {
        for fn in fns {
            names.append(fn.__name__);
        }
    }
    return ", ".join(names);
}
