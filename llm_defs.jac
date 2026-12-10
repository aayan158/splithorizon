"""The raw `by llm()` declarations, and nothing else.

Deliberately minimal. Co-locating these with walkers, or with the fixture and
verifier includes, corrupts byLLM's IR parameter table and every call dies with
`IndexError: list index out of range` out of mtir.impl.jac. A module holding
only the model handle, the declarations and their sems is the shape that works.
"""

include models;

import from os { getenv }
import from jaclang.byllm.lib { Model }

glob llm = Model(model_name=getenv("SPLITHORIZON_MODEL", "groq/llama-3.3-70b-versatile"));

# ---------------------------------------------------------------------------
# LLM declarations. Signature + return type drive the schema; sem drives intent.
# ---------------------------------------------------------------------------

def llm_classify(question: str, modules: str) -> str by llm();

sem llm_classify = """Pick the single verifier module that best fits this decision.
Answer with exactly one module name from the supplied list and nothing else.""";
sem llm_classify.question = "The decision the founders are facing.";
sem llm_classify.modules = "Comma-separated list of legal module names.";

def llm_blue(context: str, request: str, modules: str, param_keys: str, date_keys: str) -> list[ProposedMove] by llm(temperature=0.4, max_output_retries=2);

# Function-level sem only. Per-field `sem Obj.field` entries on the returned
# types crash byLLM's IR factory with an index error when coverage is partial,
# and inlining the key list here made calls hang, so guidance lives in one block
# and the key lists travel as arguments.
sem llm_blue = """Propose 2-4 distinct strategic moves for this founder.

Set `module` to one of the supplied module names. For each move set `title` (short and
imperative), `rationale` (one sentence), and any figures you can source.

A figure may only come from the founder's own request. Put it in `params` (numeric, key
from the supplied param keys) or `dates` (ISO YYYY-MM-DD, key from the supplied date
keys), and set `quote` to the exact span of their text it came from. Salaries must be
monthly; if they state an annual figure, divide by 12 and quote the annual span.

Never estimate, benchmark or infer a number. If they did not state it, omit it -- a
missing figure is filled from operator defaults downstream, an invented one corrupts the
simulation.""";
sem llm_blue.context = "The company's current numbers.";
sem llm_blue.request = "The founder's own words. The only legal source of figures.";
sem llm_blue.modules = "Legal values for module.";
sem llm_blue.param_keys = "Legal values for a param key.";
sem llm_blue.date_keys = "Legal values for a date key. Values are ISO YYYY-MM-DD.";

def llm_red(context: str, request: str, checks: str) -> list[AttackClaim] by llm(temperature=0.6, max_output_retries=2);

sem llm_red = """Attack this plan. Give the concrete ways it fails in practice.
For each attack set `claim` (one sentence naming a concrete failure mode), `severity`
(LOW, MEDIUM or HIGH) and `targets_check` (the verifier check from the supplied list that
would catch it). Never state figures: name the risk, not a magnitude.""";
sem llm_red.context = "The company's current numbers.";
sem llm_red.request = "The founder's own words.";
sem llm_red.checks = "Legal values for targets_check.";
