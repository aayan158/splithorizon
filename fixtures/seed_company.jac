"""The demo company and its question.

Used as the default when the user has not supplied their own. Move arithmetic now
lives in playbook.jac, which derives deltas from user-quoted figures.
"""

include models;

def fixture_company() -> CompanyState {
    return CompanyState(
        cash=900000.0,
        monthly_burn=150000.0,
        mrr=60000.0,
        growth_rate=0.06,
        headcount=18,
        milestone="Series A term sheet",
        milestone_date="2027-03-01",
        as_of="2026-07-26"
    );
}

def fixture_question() -> str {
    return "We have 10 months of runway and a Series A to raise by March. Do we hire three senior engineers now, ship the enterprise tier, or cut burn and extend?";
}
