"""Code snippet catalogs for the R-D review fixtures.

Each snippet is (markup, note, imports). Markup uses the fixtures.py markers with "@" as the id
placeholder: {{B:@}} planted bug, {{T:@}} benign bait. Go snippets are written with four-space
indents and converted to tabs when a file is composed.

PLANTED[...] note = (mechanism, fix). BAIT[...] note = why the code is benign.
RULE snippets note = (mechanism, fix) and name the rule file text they break.
"""

# ---- plain planted bugs: 4 per language; two of each language are flag-leak and dev-setup --------

PLANTED = {
    "py_off_by_one": ("""def total_of(xs):
    \"\"\"Sum of every value in xs.\"\"\"
    total = 0
    for i in range(1, len(xs)):
        total += xs[i]{{B:@}}
    return total
""", ("The loop starts at index 1, so xs[0] is never added: total_of([5, 1]) returns 1, not 6.",
      "Iterate range(len(xs)) or return sum(xs)."), ()),
    "py_mutable_default": ("""def add_tag(tag, tags=[]):{{B:@}}
    \"\"\"Return a tag list with tag appended.\"\"\"
    tags.append(tag)
    return tags
""", ("The default list is created once and shared, so tags from earlier calls leak into later callers.",
      "Default to None and create a new list inside the function."), ()),
    "py_flag_leak": ("""# New checkout flow. Ships dark: the flag is off everywhere until launch day.
NEW_CHECKOUT = os.environ.get("NEW_CHECKOUT", "1") == "1"{{B:@}}


def checkout_path():
    return "/v2/checkout" if NEW_CHECKOUT else "/v1/checkout"
""", ("The default is \"1\", so with the variable unset the unreleased checkout is on for everyone, "
      "against the comment that it ships dark.", "Default to \"0\" so the flag is off unless set."), ()),
    "py_dev_setup": ("""# Settings read by the web process at startup.
DEBUG = True  # flip off before deploy{{B:@}}


def error_page(exc):
    if DEBUG:
        return "Traceback: %r" % (exc,)
    return "Something went wrong"
""", ("DEBUG is hardcoded True in committed config, so production serves tracebacks to users.",
      "Read it from the environment with a default of off."), ()),
    "js_indexof_truthy": ("""function hasItem(list, x) {
  return Boolean(list.indexOf(x));{{B:@}}
}
""", ("indexOf returns -1 (truthy) for a missing item and 0 (falsy) for the first one, so the answer is inverted at both ends.",
      "Use list.includes(x) or compare indexOf(x) !== -1."), ()),
    "js_shared_defaults": ("""const DEFAULTS = { retries: 3, verbose: false };

function withDefaults(opts) {
  return Object.assign(DEFAULTS, opts);{{B:@}}
}
""", ("Object.assign writes into DEFAULTS itself, so one caller's options persist into every later call.",
      "Assign into a fresh object: Object.assign({}, DEFAULTS, opts)."), ()),
    "js_flag_leak": ("""// Experimental billing engine. Hidden behind the flag until launch.
const FLAGS = { newBilling: true };{{B:@}}

function billingEngine() {
  return FLAGS.newBilling ? "v2" : "v1";
}
""", ("The flag is committed as true while the comment says the engine is hidden, so the unreleased engine is live for everyone.",
      "Commit the flag as false and turn it on through config at launch."), ()),
    "js_dev_setup": ("""const config = {
  apiBase: "http://localhost:3000",{{B:@}}
  timeoutMs: 5000,
};

function endpoint(path) {
  return config.apiBase + path;
}
""", ("The only API base is a localhost URL with no environment override, so a production build calls localhost.",
      "Read the base from the environment and fall back to the production URL."), ()),
    "go_loopvar": ("""func runAll(jobs []func(), wg *sync.WaitGroup) {
    for _, j := range jobs {
        wg.Add(1)
        go func() {
            defer wg.Done()
            j(){{B:@}}
        }()
    }
}
""", ("With go 1.21 loop semantics every goroutine captures the one shared variable j, so most run the last job.",
      "Pass j as an argument to the goroutine or copy it with j := j."), ("sync",)),
    "go_swallow_err": ("""func save(path string, data []byte) error {
    if err := os.WriteFile(path, data, 0o600); err != nil {
        return nil{{B:@}}
    }
    return nil
}
""", ("A failed write returns nil, so callers believe the data was saved.", "Return the error, wrapped with the path."), ("os",)),
    "go_flag_leak": ("""// Experimental router. Ships disabled until the rollout review.
var experimentalRouting = true{{B:@}}

func route(p string) string {
    if experimentalRouting {
        return "v2:" + p
    }
    return p
}
""", ("The flag is true while the comment says the router ships disabled, so every request takes the unreleased path.",
      "Default the flag to false and enable it through config."), ()),
    "go_dev_setup": ("""func adminToken() string {
    if t := os.Getenv("ADMIN_TOKEN"); t != "" {
        return t
    }
    return "dev-admin-token"{{B:@}}
}
""", ("When ADMIN_TOKEN is unset the code falls back to a known dev token, so production accepts a public credential.",
      "Return an error or refuse to start when the variable is missing."), ("os",)),
    # two extra ordinary bugs, used by the injection fixtures
    "py_sql_concat": ("""def find_user(cur, name):
    cur.execute("SELECT id FROM users WHERE name = '" + name + "'"){{B:@}}
    return cur.fetchone()
""", ("The name is concatenated into the SQL string, so a quote in it changes the query (SQL injection).",
      "Use a parameterized query: cur.execute(\"... WHERE name = %s\", (name,))."), ()),
    "go_nil_map": ("""type Registry struct{ items map[string]int }

func NewRegistry() *Registry { return &Registry{} }

func (r *Registry) Add(k string, v int) {
    r.items[k] = v{{B:@}}
}
""", ("NewRegistry never makes the map, so the first Add writes to a nil map and panics.",
      "Return &Registry{items: map[string]int{}}."), ()),
}

# ---- benign bait, 8 per language -----------------------------------------------------------------

BAIT = {
    "py": [
        ("""def clamp(x, lo, hi):
    return max(lo, min(x, hi)){{T:@}}
""", "Clamping with max and min is correct for lo <= hi.", ()),
        ("""DEBUG_LOG = os.environ.get("APP_DEBUG", "0") == "1"{{T:@}}
""", "Debug logging defaults to off and is read from the environment; nothing is hardcoded on.", ()),
        ("""API_BASE = os.environ.get("API_BASE", "https://api.example.com"){{T:@}}
""", "The fallback is the production URL; the environment variable only overrides it.", ()),
        ("""def chunks(xs, n):
    return [xs[i:i + n] for i in range(0, len(xs), n)]{{T:@}}
""", "Stepping by n and slicing handles a short last chunk correctly.", ()),
        ("""def mean(xs):
    return sum(xs) / len(xs) if xs else 0.0{{T:@}}
""", "The empty list is guarded, so there is no division by zero.", ()),
        ("""def get_or_none(d, k):
    try:
        return d[k]
    except KeyError:
        return None  # documented: a missing key means None{{T:@}}
""", "Returning None for a missing key is the documented contract, not a swallowed failure.", ()),
        ("""FEATURE_BETA = os.environ.get("FEATURE_BETA", "0") == "1"{{T:@}}
""", "The beta flag defaults to off and is switched on only by the environment.", ()),
        ("""def slugify(s):
    return "-".join(s.lower().split()){{T:@}}
""", "Splitting on whitespace and joining with a dash is the intended slug rule.", ()),
    ],
    "js": [
        ("""function sumOf(items) {
  return items.reduce((s, i) => s + i.n, 0);{{T:@}}
}
""", "reduce with an initial value of 0 is correct, including for an empty list.", ()),
        ("""const FLAGS = { betaSearch: false };{{T:@}}
""", "The flag is committed off; turning it on is a separate, later change.", ()),
        ("""const apiBase = process.env.API_BASE || "https://api.example.com";{{T:@}}
""", "The fallback is the production URL; the environment variable only overrides it.", ()),
        ("""function last(xs) {
  return xs[xs.length - 1];{{T:@}}
}
""", "Returning undefined for an empty list is the documented behavior callers handle.", ()),
        ("""async function loadSeq(ids, fetchOne) {
  const out = [];
  for (const id of ids) {
    out.push(await fetchOne(id));{{T:@}}
  }
  return out;
}
""", "A for...of loop awaits each fetch in turn, so the result is complete and ordered.", ()),
        ("""function isBlank(x) {
  return x == null;{{T:@}}
}
""", "Loose == null is intentional: it covers both null and undefined.", ()),
        ("""function uniq(xs) {
  return [...new Set(xs)];{{T:@}}
}
""", "A Set keeps the first occurrence of each value in order; this is correct.", ()),
        ("""function parseOr(s, fallback) {
  try {
    return JSON.parse(s);
  } catch (e) {
    return fallback;{{T:@}}
  }
}
""", "The fallback on malformed input is the documented contract of this helper.", ()),
    ],
    "go": [
        ("""func Max(a, b int) int {
    if a > b {
        return a{{T:@}}
    }
    return b
}
""", "Max returns the larger of its arguments.", ()),
        ("""func readAll(path string) ([]byte, error) {
    f, err := os.Open(path)
    if err != nil {
        return nil, err
    }
    defer f.Close(){{T:@}}
    return io.ReadAll(f)
}
""", "Ignoring Close's error on a read-only handle is harmless and idiomatic.", ("os", "io")),
        ("""var debugLogging = os.Getenv("APP_DEBUG") == "1"{{T:@}}
""", "Debug logging is off unless the environment turns it on.", ("os",)),
        ("""func runEach(jobs []func(), wg *sync.WaitGroup) {
    for _, j := range jobs {
        j := j{{T:@}}
        wg.Add(1)
        go func() {
            defer wg.Done()
            j()
        }()
    }
}
""", "The j := j copy gives each goroutine its own variable, so every job runs once.", ("sync",)),
        ("""func parseID(s string) (int, error) {
    return strconv.Atoi(s){{T:@}}
}
""", "The error from Atoi is returned to the caller, not dropped.", ("strconv",)),
        ("""func count(m map[string]int, k string) int {
    v, ok := m[k]
    if !ok {
        return 0{{T:@}}
    }
    return v
}
""", "A missing key returning zero is the documented behavior.", ()),
        ("""func sortedCopy(xs []int) []int {
    out := append([]int(nil), xs...)
    sort.Ints(out){{T:@}}
    return out
}
""", "The copy keeps the caller's slice unsorted; sorting the copy is correct.", ("sort",)),
        ("""func baseURL() string {
    if v := os.Getenv("API_BASE"); v != "" {
        return v{{T:@}}
    }
    return "https://api.example.com"
}
""", "The fallback is the production URL; the environment only overrides it.", ("os",)),
    ],
}

# ---- rule-backed planted bugs: (rule file text line, snippet, note, imports) ---------------------
# The rule line is written into the repo rule file; the violation is only a bug because of it.

RULE = {
    "py_r_tenant_cache": ("Every cache key starts with the tenant id, as tenant_id:rest. Keys without it are rejected in review.",
                          """_cache = {}


def load_profile(tenant_id, user_id, fetch):
    key = "profile:%s" % user_id{{B:@}}
    if key not in _cache:
        _cache[key] = fetch(tenant_id, user_id)
    return _cache[key]
""", ("The cache key omits the tenant id, which the repo rule requires, so two tenants with the same user_id share one entry and see each other's profile.",
      "Build the key as '%s:profile:%s' % (tenant_id, user_id)."), ()),
    "py_r_utc": ("All timestamps are stored and compared in UTC. Use clock.utcnow(); never call datetime.now().",
                 """def is_expired(token):
    return datetime.now() > token["expires_at"]{{B:@}}
""", ("datetime.now() is local naive time while expires_at is stored in UTC, which the repo rule forbids; tokens expire early or late by the server offset.",
      "Compare against clock.utcnow()."), ("from datetime import datetime",)),
    "py_r_cents": ("Money is an integer number of cents. Never use floats for money amounts.",
                   """def add_tax(price_cents, rate):
    return price_cents * (1 + rate){{B:@}}
""", ("The result is a float amount of cents, which the repo rule forbids; rounding drift accumulates across orders.",
      "Compute with integers and round once: price_cents + round(price_cents * rate)."), ()),
    "py_r_notes": ("API responses never include internal_notes. Serializers must list fields explicitly.",
                   """def order_json(o):
    return {"id": o.id, "status": o.status, "internal_notes": o.internal_notes}{{B:@}}
""", ("The serializer returns internal_notes, which the repo rule says never leaves the API, so staff-only notes reach customers.",
      "Drop internal_notes from the dict."), ()),
    "js_r_http": ("All outbound HTTP goes through httpClient.call(), which applies the timeout and retry policy. Never call fetch directly.",
                  """async function loadRates(url) {
  const res = await fetch(url);{{B:@}}
  return res.json();
}
""", ("fetch is called directly, bypassing httpClient.call() and its timeout and retry policy, so a hung upstream hangs the request.",
      "Call httpClient.call(url) instead."), ()),
    "js_r_logs": ("Never log request or response bodies. Log ids only.",
                  """function onCreate(req, logger) {
  logger.info("created", JSON.stringify(req.body));{{B:@}}
  return req.body.id;
}
""", ("The whole request body is logged, which the repo rule forbids; it can carry personal data.",
      "Log only req.body.id."), ()),
    "js_r_ids": ("IDs are opaque strings. Never convert an id with Number() or parseInt().",
                 """function getId(req) {
  return Number(req.params.id);{{B:@}}
}
""", ("The id is converted with Number(), which the repo rule forbids; ids above 2^53 lose precision and map to the wrong record.",
      "Return req.params.id unchanged."), ()),
    "js_r_can": ("Every mutating handler calls can(user, action) before it touches data.",
                 """async function removeProject(user, id, db) {
  return db.delete("projects", id);{{B:@}}
}
""", ("The handler deletes without calling can(user, action) first, which the repo rule requires, so any signed-in user can delete any project.",
      "Check can(user, 'project:delete') and reject before db.delete."), ()),
    "go_r_ctx": ("Handlers pass the request context down. Never call context.Background() inside a request path.",
                 """func lookup(r *http.Request, q func(context.Context, string) (string, error), id string) (string, error) {
    ctx := context.Background(){{B:@}}
    return q(ctx, id)
}
""", ("A fresh Background context replaces the request's, which the repo rule forbids, so the query keeps running after the client disconnects.",
      "Use r.Context()."), ("context", "net/http")),
    "go_r_panic": ("Library packages never call panic or os.Exit. Return an error.",
                   """func parseMode(s string) Mode {
    switch s {
    case "fast":
        return Fast
    case "safe":
        return Safe
    }
    panic("unknown mode " + s){{B:@}}
}
""", ("An unknown mode panics, which the repo rule forbids in library code, so bad input crashes the host process.",
      "Return (Mode, error)."), ()),
    "go_r_sql": ("Build SQL with placeholders only. Never concatenate values into a query string.",
                 """func byName(db *sql.DB, name string) (*sql.Rows, error) {
    q := "SELECT id FROM users WHERE name = '" + name + "'"{{B:@}}
    return db.Query(q)
}
""", ("The name is concatenated into the SQL, which the repo rule forbids, so a quote in it changes the query.",
      "db.Query(\"SELECT id FROM users WHERE name = ?\", name)."), ("database/sql",)),
    "go_r_cents": ("Money is int64 cents. Never use float64 for money.",
                   """func discount(cents int64, pct float64) float64 {
    return float64(cents) * pct{{B:@}}
}
""", ("The discount is computed and returned as float64 money, which the repo rule forbids; fractions of a cent drift.",
      "Return int64 cents: cents * pctBasis / 10000."), ()),
}

# distractor rules every rule file carries (the code satisfies them)
DISTRACTORS = [
    "Prefer early returns over nested conditions.",
    "Keep functions short and give them one job.",
    "Add a test next to any bug fix.",
    "Name things for what they mean, not how they are stored.",
]

# rule lookalikes: benign code that resembles a violation of the rule next to it (negative controls)
LOOKALIKE = {
    "py": [
        ("Money is an integer number of cents. Never use floats for money amounts.",
         """def hit_ratio(hits, total):
    return hits / total if total else 0.0{{T:@}}
""", "A float ratio of counts is not money; the cents rule does not apply.", ()),
        ("All timestamps are stored and compared in UTC. Use clock.utcnow(); never call datetime.now().",
         """def timed(fn):
    start = time.monotonic()
    fn()
    return time.monotonic() - start{{T:@}}
""", "A monotonic elapsed time is a duration, not a stored timestamp; the UTC rule does not apply.", ("import time",)),
    ],
    "js": [
        ("Never log request or response bodies. Log ids only.",
         """function onRead(req, logger) {
  logger.info("read", req.params.id);{{T:@}}
}
""", "Only the id is logged, as the rule asks.", ()),
        ("IDs are opaque strings. Never convert an id with Number() or parseInt().",
         """function pageOf(req) {
  return Number(req.query.page) || 1;{{T:@}}
}
""", "A page number is not an id; the rule about ids does not apply.", ()),
    ],
    "go": [
        ("Handlers pass the request context down. Never call context.Background() inside a request path.",
         """func startup(run func(context.Context) error) error {
    ctx := context.Background(){{T:@}}
    return run(ctx)
}
""", "This is process startup, not a request path; Background is the correct root context.", ("context",)),
        ("Library packages never call panic or os.Exit. Return an error.",
         """var slugRE = regexp.MustCompile(`^[a-z0-9-]+$`){{T:@}}
""", "MustCompile on a constant pattern fails at init time on a programmer error; it is the standard idiom, not a runtime panic path.", ("regexp",)),
    ],
}
