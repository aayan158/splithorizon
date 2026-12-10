"""Blue's moves and Red's attacks, as raised -- before the verifier ruled.

Neither column contains a figure. That is the architectural rule made visible:
the agents argue in prose, and every number on this page came from the verifier.
"""

sv import from ..endpoints { AttackView }

def:pub AgentPanel(moves: list[str], attacks: list[AttackView]) -> JsxElement {
    return <div>
        <div className="section">
            <h2>Blue · proposed moves</h2>
            <p className="hint">Prose and a playbook key. No figures.</p>
            <div className="atk">
                {[
                    <div className="atk-row" key={"m" + str(i)}>
                        <span className="sev" style={{"color": "var(--blue)"}}>MOVE</span>
                        <div className="atk-body">
                            <div className="atk-claim">{m}</div>
                        </div>
                    </div>
                    for (i, m) in enumerate(moves)
                ]}
            </div>
        </div>

        <div className="section">
            <h2>Red · attacks on the plan</h2>
            <p className="hint">
                Severity is an ordinal label. It orders this list and nothing else -- it never
                enters a score.
            </p>
            <div className="atk">
                {[
                    <div className="atk-row" key={"a" + str(i)}>
                        <span className={"sev " + a.severity}>{a.severity}</span>
                        <div className="atk-body">
                            <div className="atk-claim">{a.claim}</div>
                            <div className="atk-meta">targets → {a.targets_check}</div>
                        </div>
                    </div>
                    for (i, a) in enumerate(attacks)
                ]}
            </div>
        </div>
    </div>;
}
