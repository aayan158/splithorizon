"""Canned agent responses for mock mode (the default).

These stand in for the `by llm()` calls so a full cycle runs with no network and
no API key. Shapes match the real return types exactly, quotes included, so mock
mode exercises the same extraction and formula path as live mode -- if the
provenance pipeline breaks, it breaks here too.
"""

include models;

# Crude keyword routing. Live mode classifies with the model; this exists so the
# offline demo still responds to what was actually typed.
def mock_classify(question: str) -> str {
    q = question.lower();
    hiring_words = ["hire", "hiring", "headcount", "engineer", "recruit", "team", "ae ", "sales rep"];
    launch_words = ["launch", "ship", "release", "enterprise tier", "go-to-market", "gtm", "pilot"];
    for w in hiring_words {
        if w in q {
            return "hiring";
        }
    }
    for w in launch_words {
        if w in q {
            return "launch";
        }
    }
    return "runway";
}

def mock_blue(context: str, depth: int) -> list[ProposedMove] {
    if depth >= 1 {
        return [
            ProposedMove(
                title="Freeze hiring and raise a bridge",
                rationale="Buys months without touching the product roadmap.",
                module="runway",
                params=[
                    MoveParam(key="raise_amount", value=750000.0, quote="raise a bridge"),
                    MoveParam(key="burn_cut_monthly", value=8000.0, quote="freeze hiring")
                ]
            ),
            ProposedMove(
                title="Narrow the launch to one paid pilot",
                rationale="Keeps the enterprise proof point at a fraction of the infra and support load.",
                module="launch",
                params=[
                    MoveParam(key="infra_monthly_cost", value=4000.0, quote="one paid pilot"),
                    MoveParam(key="expected_new_mrr", value=9000.0, quote="paid pilot"),
                    MoveParam(key="projected_monthly_tickets", value=300.0, quote="one pilot"),
                    MoveParam(key="support_headcount", value=4.0, quote="current support team")
                ],
                dates=[
                    MoveDate(key="launch_date", value="2026-11-01", quote="one paid pilot"),
                    MoveDate(key="latest_dependency", value="2026-10-10", quote="pilot dependencies")
                ]
            )
        ];
    }
    return [
        ProposedMove(
            title="Hire three senior engineers now",
            rationale="Ships the enterprise tier faster and strengthens the Series A story.",
            module="hiring",
            params=[
                MoveParam(key="hires", value=3.0, quote="hire three senior engineers"),
                MoveParam(key="base_salary_monthly", value=15000.0, quote="senior engineers")
            ],
            dates=[MoveDate(key="needed_by", value="2027-03-01", quote="Series A to raise by March")]
        ),
        ProposedMove(
            title="Ship the enterprise tier with the current team",
            rationale="Adds contracted revenue before the raise without growing headcount.",
            module="launch",
            params=[
                MoveParam(key="infra_monthly_cost", value=12000.0, quote="ship the enterprise tier"),
                MoveParam(key="expected_new_mrr", value=22000.0, quote="enterprise tier"),
                MoveParam(key="projected_monthly_tickets", value=1200.0, quote="enterprise tier"),
                MoveParam(key="support_headcount", value=4.0, quote="current team")
            ],
            dates=[
                MoveDate(key="launch_date", value="2026-12-01", quote="ship the enterprise tier"),
                MoveDate(key="latest_dependency", value="2026-11-15", quote="enterprise tier")
            ]
        ),
        ProposedMove(
            title="Cut burn 20% and extend runway",
            rationale="Trades growth for time so the raise happens from strength, not desperation.",
            module="runway",
            params=[
                MoveParam(key="burn_cut_monthly", value=30000.0, quote="cut burn and extend"),
                MoveParam(key="headcount_reduction", value=3.0, quote="cut burn")
            ]
        )
    ];
}

def mock_red(context: str, depth: int) -> list[AttackClaim] {
    if depth >= 1 {
        return [
            AttackClaim(
                claim="A bridge round at these metrics reprices the Series A and signals weakness to the lead investor.",
                severity=Severity.HIGH,
                targets_check="dilution_at_current_metrics"
            ),
            AttackClaim(
                claim="Freezing hiring stalls the roadmap the enterprise logos were sold on, so renewals slip.",
                severity=Severity.MEDIUM,
                targets_check="latest_raise_start"
            ),
            AttackClaim(
                claim="A single pilot is one logo away from proving nothing; the enterprise motion stays unvalidated.",
                severity=Severity.MEDIUM,
                targets_check="support_capacity"
            )
        ];
    }
    return [
        AttackClaim(
            claim="Hiring three seniors pushes cash out ahead of the Series A date; you would be raising with under a quarter of buffer.",
            severity=Severity.HIGH,
            targets_check="milestone_before_cash_out"
        ),
        AttackClaim(
            claim="Enterprise support load is projected off a pilot with no committed logos; ticket volume could double.",
            severity=Severity.MEDIUM,
            targets_check="support_capacity"
        ),
        AttackClaim(
            claim="Cutting burn 20% slows growth right when investors will be diligencing the growth rate.",
            severity=Severity.MEDIUM,
            targets_check="revenue_per_head"
        ),
        AttackClaim(
            claim="A bridge round at these metrics reprices the Series A and signals weakness to the lead.",
            severity=Severity.LOW,
            targets_check="dilution_at_current_metrics"
        )
    ];
}
