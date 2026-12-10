"""Score decomposition -- four independent components, never a composite score.

Survival gets a sequential bar because it is a magnitude; milestone and burn
delta are status/delta cues carrying an icon and a label, never colour alone.
"""

sv import from ..endpoints { BranchScore }

def one_dp(v: float) -> str {
    if v >= 999.0 {
        return "inf";
    }
    tenths = round(v * 10.0) as float;
    return str(tenths / 10.0);
}

def signed_k(v: float) -> str {
    k = round(v / 1000.0) as float;
    if k > 0.0 {
        return "+" + str(k) + "k";
    }
    return str(k) + "k";
}

def:pub ScoreTable(scores: list[BranchScore]) -> JsxElement {
    if len(scores) == 0 {
        return <p className="empty">No branch survived verification.</p>;
    }

    longest = 1.0;
    for s in scores {
        capped = 36.0 if s.survival_months >= 999.0 else s.survival_months;
        if capped > longest {
            longest = capped;
        }
    }

    return <table className="tbl">
        <thead>
            <tr>
                <th>branch</th>
                <th>survival</th>
                <th>milestone</th>
                <th>unmitigated</th>
                <th>burn delta</th>
                <th>move</th>
            </tr>
        </thead>
        <tbody>
            {[
                <tr className={"top" if i == 0 else ""} key={s.bid}>
                    <td className="num"><span className="bid">{s.bid}</span></td>
                    <td>
                        <div className="bar-wrap">
                            <div className="bar-track">
                                <div
                                    className="bar-fill"
                                    style={{
                                        "width": str(
                                            round(
                                                (36.0 if s.survival_months >= 999.0 else s.survival_months)
                                                / longest * 100.0
                                            )
                                        ) + "%"
                                    }}
                                />
                            </div>
                            <span className="num">{one_dp(s.survival_months)} mo</span>
                        </div>
                    </td>
                    <td>
                        <span className={"hit y" if s.milestone_hit else "hit n"}>
                            {"✓ hits" if s.milestone_hit else "✕ misses"}
                        </span>
                    </td>
                    <td className="num">{str(s.unmitigated_attacks)}</td>
                    <td className={"num delta good" if s.cost_delta <= 0.0 else "num delta bad"}>
                        {signed_k(s.cost_delta)}
                    </td>
                    <td>{s.move}</td>
                </tr>
                for (i, s) in enumerate(scores)
            ]}
        </tbody>
    </table>;
}
