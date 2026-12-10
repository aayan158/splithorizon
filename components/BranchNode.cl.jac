"""One branch in the tree, rendered recursively.

Failed checks are always visible -- a branch dying on arithmetic is the point of
the project, so the evidence that killed it is never behind a toggle. Passing
checks collapse.
"""

sv import from ..endpoints { BranchView, Provenance }

def one_dp(v: float) -> str {
    if v >= 999.0 {
        return "inf";
    }
    tenths = round(v * 10.0) as float;
    return str(tenths / 10.0);
}

def thousands(v: float) -> str {
    return str(round(v / 1000.0)) + "k";
}

def:pub BranchNode(branch: BranchView) -> JsxElement {
    has showPassing: bool = False;

    def toggle(e: MouseEvent) {
        showPassing = not showPassing;
    }

    failed = [e for e in branch.evidence if not e.passed];
    passing = [e for e in branch.evidence if e.passed];

    # An attack whose target check never ran for this module proves nothing
    # either way, so it is reported separately from a landed one.
    mitigated = [a for a in branch.attacks if a.evaluated and a.mitigated];
    unmitigated = [a for a in branch.attacks if a.evaluated and not a.mitigated];
    unevaluated = [a for a in branch.attacks if not a.evaluated];

    quoted = [p for p in branch.provenance if p.source == "user"];
    assumed = [p for p in branch.provenance if p.source != "user"];

    return <div className="branch">
        <div className={"card alive" if branch.alive else "card dead"}>
            <div className="card-head">
                <span className="bid">{branch.bid}</span>
                <span className="move">{branch.move}</span>
                <span className={"state-badge alive" if branch.alive else "state-badge dead"}>
                    {"● SURVIVES" if branch.alive else "✕ KILLED"}
                </span>
                <span className="mod">{branch.module}</span>
            </div>

            <div className="metrics">
                <span>runway <span className="mv">{one_dp(branch.runway_months)} mo</span></span>
                <span>cash out <span className="mv">{branch.cash_out}</span></span>
                <span>milestone <span className="mv">{branch.milestone_date}</span></span>
                <span>burn <span className="mv">{thousands(branch.monthly_burn)}</span></span>
                <span>mrr <span className="mv">{thousands(branch.mrr)}</span></span>
                <span>heads <span className="mv">{str(branch.headcount)}</span></span>
            </div>

            {<div className="kill">killed: {branch.kill_reason}</div> if not branch.alive else None}

            {<div className="prov">
                {[
                    <span className="pchip user" key={"q" + str(i)} title={"quoted from: " + p.quote}>
                        {p.key} <span className="psrc">“{p.quote}”</span>
                    </span>
                    for (i, p) in enumerate(quoted)
                ]}
                {[
                    <span className="pchip op" key={"o" + str(i)}>
                        {p.key} <span className="psrc">assumed</span>
                    </span>
                    for (i, p) in enumerate(assumed)
                ]}
            </div> if len(branch.provenance) > 0 else None}

            <div className="evidence">
                {[
                    <div className="ev fail" key={"f" + str(i)}>
                        <span className="mark">✕</span>
                        <span className="cname">{ev.check}</span>
                        <span>{ev.detail}</span>
                    </div>
                    for (i, ev) in enumerate(failed)
                ]}
                {[
                    <div className="ev ok" key={"p" + str(i)}>
                        <span className="mark">✓</span>
                        <span className="cname">{ev.check}</span>
                        <span>{ev.detail}</span>
                    </div>
                    for (i, ev) in enumerate(passing)
                ] if showPassing else None}
            </div>

            {<button className="more" onClick={toggle}>
                {("hide " if showPassing else "show ") + str(len(passing)) + " passing check(s)"}
            </button> if len(passing) > 0 else None}

            {<div className="verdicts">
                <span className="vtag mit">{str(len(mitigated))} mitigated</span>
                <span className="vtag unmit">{str(len(unmitigated))} unmitigated</span>
                <span className="vtag unev">{str(len(unevaluated))} not applicable</span>
            </div> if len(branch.attacks) > 0 else None}

            {[
                <div className="ev fail" key={"u" + str(i)}>
                    <span className="mark">▲</span>
                    <span className="cname">{a.targets_check}</span>
                    <span>{a.claim}</span>
                </div>
                for (i, a) in enumerate(unmitigated)
            ]}
        </div>

        {<div className="kids">
            {[
                <BranchNode branch={kid} key={kid.bid}/>
                for kid in branch.children
            ]}
        </div> if len(branch.children) > 0 else None}
    </div>;
}
