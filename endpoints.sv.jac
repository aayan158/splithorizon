"""HTTP surface for SplitHorizon.

Explicitly server-side (`.sv.jac`) so the client's `sv import` generates an
RPC stub against it.

Imports are selective on purpose: `include` would merge every symbol in the
engine into this module and `jac start` would publish all ~50 of them as
endpoints -- which also breaks schema generation, since some internal archetype
field names are not valid Pydantic fields. Exactly one walker belongs on the wire.

Overrides default to -1 meaning "use the fixture value", so the client can vary
one input without restating the whole company.
"""

import from models {
    CompanyState, Config, SimResult, BranchView, BranchScore, AttackView, EvidenceView
}
import from engine { run_cycle }
import from fixtures.seed_company { fixture_company, fixture_question }

walker:pub RunSimulation {
    has cash: float = -1.0;
    has monthly_burn: float = -1.0;
    has mrr: float = -1.0;
    has headcount: int = -1;
    has milestone_date: str = "";
    has question: str = "";
    has reports: list[SimResult] = [];

    can go with Root entry {
        # `as` casts: selective imports cross a module boundary the checker
        # treats as Unknown (jac-types, any-boundary fixes).
        base = fixture_company() as CompanyState;
        if self.cash >= 0.0 {
            base.cash = self.cash;
        }
        if self.monthly_burn >= 0.0 {
            base.monthly_burn = self.monthly_burn;
        }
        if self.mrr >= 0.0 {
            base.mrr = self.mrr;
        }
        if self.headcount >= 0 {
            base.headcount = self.headcount;
        }
        if self.milestone_date != "" {
            base.milestone_date = self.milestone_date;
        }
        q = self.question if self.question != "" else fixture_question() as str;
        result = run_cycle(base, q, Config()) as SimResult;
        report result;
    }
}
