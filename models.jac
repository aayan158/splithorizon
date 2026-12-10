"""SplitHorizon data model: value types (obj), graph archetypes (node/edge), tuning constants."""

# ---------------------------------------------------------------------------
# Value types
#
# CompanyState is an `obj`, not a `node`. Branches must each carry a full,
# independently mutated copy, and deepcopy() on a Jac node recurses forever
# through its graph anchor. obj gives value semantics; node gives graph
# identity. Copying wants a value.
# ---------------------------------------------------------------------------

obj CompanyState {
    has cash: float;
    has monthly_burn: float;
    has mrr: float;
    has growth_rate: float;
    has headcount: int;
    has milestone: str;
    has milestone_date: str;
    has as_of: str;
}

obj Config {
    has burden_multiplier: float = 1.3;
    has fundraise_months: float = 5.0;
    has min_runway_months: float = 3.0;
    has revenue_per_head_floor: float = 2500.0;
    has max_dilution_pct: float = 25.0;
    has target_raise: float = 6000000.0;
    has target_post_money: float = 30000000.0;
    has max_new_burn_ratio: float = 0.75;
    has tickets_per_support_head: float = 400.0;

    # Operator fallbacks. Used only when the user's text does not state the
    # figure; every one of these is tagged `operator` in the provenance list, so
    # an assumption never passes for something the founder actually said.
    has default_salary_monthly: float = 14000.0;
    has default_time_to_hire_months: float = 2.0;
    has default_ramp_months: float = 3.0;
    has default_infra_budget: float = 15000.0;
    has default_support_headcount: float = 3.0;
}

obj CheckResult {
    has name: str;
    has value: float;
    has passed: bool;
    has detail: str;
}

# Uniform argument to every check function in the registry. Adding a module
# means appending checks, never widening this signature.
obj CheckContext {
    has state: CompanyState;
    has cfg: Config;
    has effect: MoveEffect;
}

# A move's *arithmetic* is computed by playbook.jac from figures the founder
# stated. The model never authors a delta; it supplies quoted inputs at most.
obj MoveEffect {
    has kind: str;
    has module: str;
    has label: str;
    has cash_delta: float = 0.0;
    has burn_delta: float = 0.0;
    has mrr_delta: float = 0.0;
    has growth_delta: float = 0.0;
    has headcount_delta: int = 0;
    has nums: dict[str, float] = {};
    has dates: dict[str, str] = {};
    has modelled: bool = True;
    # One entry per figure above, so every number on screen can name its origin.
    has provenance: list[Provenance] = [];
}

# A figure the model TRANSCRIBED from the user's own words, never authored.
# `quote` is the span it came from, and is what makes that auditable: an empty
# quote means the model could not point at the source, and the value is dropped.
obj MoveParam {
    has key: str;
    has value: float;
    has quote: str;
}

obj MoveDate {
    has key: str;
    has value: str;
    has quote: str;
}

# What Blue returns: prose, a module, and any figures it could quote back.
obj ProposedMove {
    has title: str;
    has rationale: str;
    has module: str;
    has playbook_kind: str = "";
    has params: list[MoveParam] = [];
    has dates: list[MoveDate] = [];
}

# Where a single number in a MoveEffect came from.
#   user     -- quoted from the user's own text
#   operator -- a Config default, chosen by us
#   fixture  -- the canned demo playbook
obj Provenance {
    has key: str;
    has source: str;
    has quote: str;
}

enum Severity {
    LOW,
    MEDIUM,
    HIGH
}

# What Red returns. `severity` is an ordinal label, not a magnitude: it orders
# and colours display only, and never enters arithmetic. `targets_check` names
# a verifier check, so mitigation is decided by deterministic evidence.
obj AttackClaim {
    has claim: str;
    has severity: Severity;
    has targets_check: str;
}

obj BranchScore {
    has bid: str;
    has move: str;
    has depth: int;
    has survival_months: float;
    has milestone_hit: bool;
    has unmitigated_attacks: int;
    has cost_delta: float;
    has citations: list[str] = [];
}

# ---------------------------------------------------------------------------
# Wire types. The graph is the source of truth; these are the flattened,
# serializable projection the web client renders. Typed objects hydrate on the
# client, so the UI gets real attribute access rather than dict keys.
# ---------------------------------------------------------------------------

obj EvidenceView {
    has check: str;
    has value: float;
    has passed: bool;
    has detail: str;
}

obj AttackView {
    has claim: str;
    has severity: str;
    has targets_check: str;
    has mitigated: bool;
    has evaluated: bool;
}

obj BranchView {
    has bid: str;
    has move: str;
    has module: str;
    has depth: int;
    has alive: bool;
    has kill_reason: str;
    has runway_months: float;
    has cash_out: str;
    has milestone_date: str;
    has cash: float;
    has monthly_burn: float;
    has mrr: float;
    has headcount: int;
    has evidence: list[EvidenceView] = [];
    has attacks: list[AttackView] = [];
    has provenance: list[Provenance] = [];
    has rationale: str = "";
    has children: list[BranchView] = [];
}

obj SimResult {
    has question: str;
    has module: str;
    has mock: bool;
    has baseline: CompanyState;
    has baseline_runway: float;
    has baseline_cash_out: str;
    has moves: list[str] = [];
    has attacks: list[AttackView] = [];
    has tree: list[BranchView] = [];
    has scores: list[BranchScore] = [];
    has recommendation: str = "";
    has citations: list[str] = [];
    has warnings: list[str] = [];
}

# ---------------------------------------------------------------------------
# Graph archetypes
# ---------------------------------------------------------------------------

node Decision {
    has question: str;
    has module: str;
}

node Branch {
    has bid: str;
    has move: str;
    has state: CompanyState;
    has effect: MoveEffect;
    has rationale: str = "";
    has depth: int = 0;
    has alive: bool = True;
    has verified: bool = False;
    has kill_reason: str = "";
}

node Attack {
    has claim: str;
    has severity: Severity;
    has targets_check: str;
    has mitigated: bool = False;
    # False when the targeted check never ran for this branch's module. Such an
    # attack is unevaluated, not unmitigated, and must not count against a score.
    has evaluated: bool = False;
}

node Evidence {
    has check: str;
    has value: float;
    has passed: bool;
    has detail: str;
}

edge leads_to {}
edge derives_from {}
edge attacks {}
edge verified_by {}

# ---------------------------------------------------------------------------
# Hard limits
# ---------------------------------------------------------------------------

glob MAX_BRANCH_DEPTH: int = 2;
glob SPINE_MODULE: str = "runway";
