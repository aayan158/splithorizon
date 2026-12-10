"""Seed, Blue and Red as graph walkers.

These live apart from agents.jac deliberately. Declaring a walker in the same
module as a `by llm()` function corrupts byLLM's IR parameter table: the call
then dies with `IndexError: list index out of range` from mtir.impl.jac, which
reads like a provider fault but is purely a co-location problem.

Imported, not `include`d, so the by-llm declarations are never re-declared here.
"""

include models;
import from agents { agent_classify, agent_blue, agent_red }
import from verifier { CHECKS }

walker Seed {
    has question: str;
    has decision: Decision | None = None;

    can seed with Root entry {
        modules = ", ".join(CHECKS.keys());
        module = (agent_classify(self.question, modules) as str).strip();
        if module not in CHECKS {
            module = SPINE_MODULE;
        }
        d = Decision(question=self.question, module=module);
        here +>: leads_to() :+> d;
        self.decision = d;
    }
}

walker Blue {
    has context: str;
    has request: str = "";
    has depth: int = 0;
    has moves: list[ProposedMove] = [];

    can propose with Root entry {
        self.moves = agent_blue(self.context, self.request, self.depth);
    }
}

walker Red {
    has context: str;
    has request: str = "";
    has depth: int = 0;
    has attacks: list[AttackClaim] = [];

    can assault with Root entry {
        self.attacks = agent_red(self.context, self.request, self.depth);
    }
}
