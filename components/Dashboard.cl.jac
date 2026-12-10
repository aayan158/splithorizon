"""SplitHorizon dashboard -- the stateful shell.

Owns the inputs and the last result; the sections below it are presentational.
Every figure rendered here came back from the verifier over the wire.
"""

import from .BranchNode { BranchNode }
import from .ScoreTable { ScoreTable }
import from .AgentPanel { AgentPanel }

sv import from ..endpoints { RunSimulation, SimResult, BranchView, BranchScore, AttackView, Provenance }

def as_num(s: str, fallback: float) -> float {
    t = s.strip();
    if t == "" {
        return fallback;
    }
    return float(t);
}

def one_dp(v: float) -> str {
    if v >= 999.0 {
        return "inf";
    }
    tenths = round(v * 10.0) as float;
    return str(tenths / 10.0);
}

def:pub Dashboard() -> JsxElement {
    has cash: str = "900000";
    has burn: str = "150000";
    has mrr: str = "60000";
    has heads: str = "18";
    has milestone: str = "2027-03-01";
    has request: str = "We have 10 months of runway and a Series A to raise by March. Do we hire three senior engineers now, ship the enterprise tier, or cut burn and extend?";

    has busy: bool = False;
    has ran: bool = False;
    has failure: str = "";
    has theme: str = "dark";

    has question: str = "";
    has module: str = "";
    has mock: bool = True;
    has baseRunway: float = 0.0;
    has baseCashOut: str = "";
    has moves: list[str] = [];
    has attacks: list[AttackView] = [];
    has tree: list[BranchView] = [];
    has scores: list[BranchScore] = [];
    has reco: str = "";
    has cites: list[str] = [];
    has warnings: list[str] = [];

    async def simulate -> None {
        busy = True;
        failure = "";
        try {
            result = root spawn RunSimulation(
                cash=as_num(cash, 900000.0),
                monthly_burn=as_num(burn, 150000.0),
                mrr=as_num(mrr, 60000.0),
                headcount=as_num(heads, 18.0) as int,
                milestone_date=milestone,
                question=request
            );
            if result.reports and len(result.reports) > 0 {
                r = result.reports[0];
                question = r.question;
                module = r.module;
                mock = r.mock;
                baseRunway = r.baseline_runway;
                baseCashOut = r.baseline_cash_out;
                moves = r.moves;
                attacks = r.attacks;
                tree = r.tree;
                scores = r.scores;
                reco = r.recommendation;
                cites = r.citations;
                warnings = r.warnings;
                ran = True;
            } else {
                failure = "The simulation returned no result.";
            }
        } except Exception as exc {
            failure = str(exc);
        }
        busy = False;
    }

    async can with entry {
        simulate();
    }

    def onRun(e: MouseEvent) {
        simulate();
    }

    def onTheme(e: MouseEvent) {
        next = "light" if theme == "dark" else "dark";
        theme = next;
        document.documentElement.setAttribute("data-theme", next);
    }

    def onRequest(e: ChangeEvent) { request = e.target.value; }
    def onCash(e: ChangeEvent) { cash = e.target.value; }
    def onBurn(e: ChangeEvent) { burn = e.target.value; }
    def onMrr(e: ChangeEvent) { mrr = e.target.value; }
    def onHeads(e: ChangeEvent) { heads = e.target.value; }
    def onMilestone(e: ChangeEvent) { milestone = e.target.value; }

    dead_count = 0;
    for b in tree {
        if not b.alive {
            dead_count += 1;
        }
    }

    return <div className="shell">
        <div className="masthead">
            <div>
                <h1 className="wordmark">SplitHorizon</h1>
                <p className="tagline">
                    The LLM proposes, tools compute. Blue and Red argue in prose; a deterministic
                    verifier does every calculation and kills the branches that fail arithmetic.
                </p>
            </div>
            <div className="masthead-right">
                <span className={"pill mock" if mock else "pill live"}>
                    <span className="dot"/>
                    {"MOCK · no network" if mock else "LIVE · byllm"}
                </span>
                <button className="theme" onClick={onTheme} title="Toggle light / dark">
                    {"◐ light" if theme == "dark" else "◑ dark"}
                </button>
            </div>
        </div>

        <div className="ask">
            <label htmlFor="f-request">your situation and the decision you are weighing</label>
            <textarea
                id="f-request"
                rows={4}
                value={request}
                onChange={onRequest}
                placeholder="e.g. We're burning 200k/mo with 1.1M in the bank. We want to hire 4 AEs at 140k and move upmarket before our Series A in June."
            />
            <p className="ask-note">
                Figures are read from your words and quoted back. Anything you leave out uses an
                operator default, labelled as such — the model never invents a number.
            </p>
        </div>

        <div className="controls">
            <div className="field">
                <label htmlFor="f-cash">cash</label>
                <input id="f-cash" value={cash} onChange={onCash}/>
            </div>
            <div className="field">
                <label htmlFor="f-burn">monthly burn</label>
                <input id="f-burn" value={burn} onChange={onBurn}/>
            </div>
            <div className="field">
                <label htmlFor="f-mrr">mrr</label>
                <input id="f-mrr" value={mrr} onChange={onMrr}/>
            </div>
            <div className="field">
                <label htmlFor="f-heads">headcount</label>
                <input id="f-heads" value={heads} onChange={onHeads}/>
            </div>
            <div className="field">
                <label htmlFor="f-milestone">milestone date</label>
                <input id="f-milestone" value={milestone} onChange={onMilestone}/>
            </div>
            <button className="run" onClick={onRun} disabled={busy}>
                {"Simulating…" if busy else "Run simulation"}
            </button>
        </div>

        {<div className="errbox">{failure}</div> if failure != "" else None}

        {<div className="warnbox">
            {[<div key={"w" + str(i)}>⚠ {w}</div> for (i, w) in enumerate(warnings)]}
        </div> if len(warnings) > 0 else None}

        {<div>
            <div className="tiles">
                <div className="tile">
                    <div className="k">baseline runway</div>
                    <div className="v">{one_dp(baseRunway)} mo</div>
                    <div className="sub">no move taken</div>
                </div>
                <div className="tile">
                    <div className="k">baseline cash out</div>
                    <div className="v">{baseCashOut}</div>
                    <div className="sub">milestone {milestone}</div>
                </div>
                <div className="tile">
                    <div className="k">branches</div>
                    <div className="v">{str(len(scores))} live</div>
                    <div className="sub">{str(dead_count)} killed at depth 1</div>
                </div>
                <div className="tile">
                    <div className="k">module</div>
                    <div className="v">{module}</div>
                    <div className="sub">+ runway spine</div>
                </div>
            </div>

            <div className="reco">
                <h2>Recommendation</h2>
                <p>{reco}</p>
                <ul className="cites">
                    {[<li key={"c" + str(i)}>{c}</li> for (i, c) in enumerate(cites)]}
                </ul>
            </div>

            <div className="section">
                <h2>Branch tree · depth cap 2</h2>
                <p className="hint">{question}</p>
                <div className="legend">
                    <span><span className="swatch" style={{"background": "var(--good)"}}/> survives verification</span>
                    <span><span className="swatch" style={{"background": "var(--critical)"}}/> killed by a check</span>
                </div>
                {[<BranchNode branch={b} key={b.bid}/> for b in tree]}
            </div>

            <div className="split">
                <div className="section">
                    <h2>Score decomposition</h2>
                    <p className="hint">
                        Four independent components, ranked deterministically. No confidence
                        percentage is emitted anywhere.
                    </p>
                    <ScoreTable scores={scores}/>
                </div>
                <AgentPanel moves={moves} attacks={attacks}/>
            </div>
        </div> if ran else None}
    </div>;
}
