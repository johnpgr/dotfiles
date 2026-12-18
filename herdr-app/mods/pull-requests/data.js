// What GitHub knows about the open pull requests of the repository the focused pane is in, read
// with `gh` (its own login) in one GraphQL query per 100 pull requests, and the ways to group them.
// Nothing here writes to GitHub, and nothing touches the app but `exec`, so it runs under `node`.
//
// Any repository works without settings: draft state, review decision, merge conflicts and check
// status come first, and labels are read by the spellings repositories commonly use
// (priorityOf, typeOf, areaOf below).

import { exec } from "herdr";

const TIMEOUT = 30000;
const HOST = "github.com";
const PAGES = 5;

// As many of each as GitHub lets a pull request have (10 assignees, 100 labels), so that nothing
// goes missing unsaid.
const QUERY = `query($owner:String!,$name:String!,$cursor:String){repository(owner:$owner,name:$name){
nameWithOwner
labels(first:100){nodes{name}}
pullRequests(first:100,after:$cursor,states:OPEN,orderBy:{field:UPDATED_AT,direction:DESC}){
totalCount pageInfo{hasNextPage endCursor}
nodes{number title url body createdAt updatedAt isDraft reviewDecision mergeable mergeStateStatus
headRefName baseRefName
author{login}
comments{totalCount}
assignees(first:10){nodes{login}}
labels(first:100){nodes{name color}}
commits(last:1){nodes{commit{statusCheckRollup{state}}}}
}}}}`;

// The GitHub repository of a git root: `owner/name`, with the host before it when that isn't github.com
// (`git.example.com/owner/name`, as `gh` writes it), or null (with gh's error) when it is not on GitHub.
export async function repoOf(root, on) {
  const view = await exec("gh", ["repo", "view", "--json", "url", "-q", ".url"], { cwd: root, on, timeout: TIMEOUT });
  const [, host, repo] = /^https?:\/\/([^/]+)\/([^/]+\/[^/]+?)\/?$/.exec(view.stdout.trim()) ?? [];
  return { repo: view.code === 0 && repo ? (host === HOST ? repo : `${host}/${repo}`) : null, error: view.code === 0 ? null : (view.stderr || view.stdout).trim() };
}

// Does gh's error say that its login can't see the repository (any more), or that it has none? Not when
// GitHub is out of reach or the rate limit is used up: that passes, and says nothing about access.
export function isDenied(error) {
  return !/rate limit/i.test(error) && /could not resolve to a repository|bad credentials|http 40[13]\b|gh auth login|saml enforcement|not accessible by/i.test(error);
}

// The open pull requests (the last changed, at most 500), and how many there are in all (`total`).
// `go()` is asked before each page after the first: once it says no, nothing more is run and the
// answer is null.
export async function fetchPulls(repo, root, on, go = () => true) {
  const [name, owner, host = HOST] = repo.split("/").reverse();
  const all = [];
  let cursor = null, total = 0;
  for (let page = 0; page < PAGES; page++) {
    if (page && !go()) return null;
    // `-f`, never `-F`, which sends a repository called `2048` as a number and is refused.
    // The host is always named: without it `gh api` asks its default one, whatever the checkout's is.
    const args = ["api", "graphql", "--hostname", host, "-f", `query=${QUERY}`, "-f", `owner=${owner}`, "-f", `name=${name}`];
    if (cursor) args.push("-f", `cursor=${cursor}`);
    const r = await exec("gh", args, { cwd: root, on, timeout: TIMEOUT });
    if (r.code !== 0) throw new Error((r.stderr || r.stdout).trim() || `gh exited ${r.code}`);
    const { pullRequests, nameWithOwner } = JSON.parse(r.stdout)?.data?.repository ?? {};
    if (!pullRequests) throw new Error("GitHub returned no pull requests");
    all.push(...pullRequests.nodes.map(n => normalize(n, nameWithOwner)));
    total = pullRequests.totalCount;
    if (!pullRequests.pageInfo.hasNextPage) break;
    cursor = pullRequests.pageInfo.endCursor;
  }
  return { pulls: all, total };
}

// ---- What labels say, by common conventions ----

// Words that name a priority level, after a `priority` prefix or before a `priority` suffix.
// Kubernetes' names (`priority/critical-urgent`...) are among them.
const PRIORITY_WORDS = [
  ["critical", "urgent", "blocker", "highest", "showstopper", "critical-urgent"],
  ["high", "important", "major", "important-soon"],
  ["medium", "normal", "moderate", "mid", "important-longterm"],
  ["low", "lowest", "minor", "trivial", "backlog", "someday", "awaiting-more-evidence"],
];

function priorityWord(word) {
  const w = word.trim().replace(/\s+/g, "-");
  const n = /^p?([0-9])$/.exec(w);
  if (n) return Math.min(3, Number(n[1]));
  const k = PRIORITY_WORDS.findIndex(words => words.includes(w));
  return k < 0 ? null : k;
}

// The priority a label names, 0 (most urgent) to 3, or null: `priority:P1`, `P1`, `P1: High`,
// `priority-2`, `priority: high`, `priority/critical-urgent`, `high priority`, `prio:low`...
// Levels past 3 (`P4`) count as 3.
export function priorityOf(name) {
  const s = name.trim().toLowerCase();
  const bare = /^p([0-9])(?![a-z0-9])/.exec(s);
  if (bare) return Math.min(3, Number(bare[1]));
  const before = /^(?:priority|prio|pri)\s*[:/\-_ ]\s*(.+)$/.exec(s);
  if (before) return priorityWord(before[1]);
  const after = /^(.+?)[\s\-_]+priority$/.exec(s);
  if (after) return priorityWord(after[1]);
  return null;
}

// A type label's name without its prefix (`type:bug`, `kind/feature`, or one of the common
// bare type names), or null.
export const TYPE_ORDER = ["bug", "security", "performance", "feature", "enhancement", "task", "refactor", "tech-debt", "chore", "documentation", "question"];

export function typeOf(name) {
  const m = /^(?:type|kind)\s*[:/]\s*(.+)$/i.exec(name.trim());
  if (m) return m[1].trim();
  return TYPE_ORDER.includes(name.trim().toLowerCase()) ? name.trim() : null;
}

// An area label's name without its prefix (`area:ui`, `area/ui`, `component:api`, `scope:docs`), or null.
export function areaOf(name) {
  const m = /^(?:area|component|scope)\s*[:/]\s*(.+)$/i.exec(name.trim());
  return m ? m[1].trim() : null;
}

// What a pull request's labels say.
export function classify(names) {
  const levels = names.map(priorityOf).filter(p => p !== null);
  return {
    priority: levels.length ? Math.min(...levels) : null,
    areas: [...new Set(names.map(areaOf).filter(Boolean))],
    types: [...new Set(names.map(typeOf).filter(Boolean))],
  };
}

export const isPriority = name => priorityOf(name) !== null;

function normalize(n, _own) {
  const labels = n.labels.nodes.map(l => ({ name: l.name, color: `#${l.color}` }));
  const names = labels.map(l => l.name);
  return {
    number: n.number,
    title: n.title,
    url: n.url,
    body: (n.body ?? "").trim(),
    created: Date.parse(n.createdAt),
    updated: Date.parse(n.updatedAt),
    draft: Boolean(n.isDraft),
    review: n.reviewDecision ?? null,
    mergeable: n.mergeable ?? null,
    mergeState: n.mergeStateStatus ?? null,
    checks: n.commits?.nodes?.[0]?.commit?.statusCheckRollup?.state ?? null,
    head: n.headRefName ?? "",
    base: n.baseRefName ?? "",
    author: n.author?.login ?? null,
    comments: n.comments.totalCount,
    assignees: n.assignees.nodes.map(a => a.login),
    labels,
    names,
    ...classify(names),
  };
}

// The state that decides which group a pull request is in and what needs attention first.
// Each pull request belongs to exactly one.
export function statusOf(p) {
  if (p.draft) return "draft";
  if (p.review === "CHANGES_REQUESTED") return "changes";
  if (p.mergeable === "CONFLICTING") return "conflict";
  if (p.checks === "FAILURE" || p.checks === "ERROR") return "failing";
  if (p.review === "APPROVED") return "approved";
  return "review";
}

export const ATTENTION = ["changes", "conflict", "failing"];
export const needsAttention = p => ATTENTION.includes(statusOf(p));

// What needs attention goes first, then by priority, release labels and type.
function weight(p) {
  const rank = { changes: 0, conflict: 1, failing: 2, review: 3, approved: 4, draft: 5 }[statusOf(p)] ?? 6;
  return rank * 100 + (p.priority ?? 4) * 10
    - (p.names.includes("release") ? 5 : 0)
    - (p.types.some(x => x.toLowerCase() === "bug") ? 2 : 0);
}

export function sorted(list) {
  return [...list].sort((a, b) => weight(a) - weight(b) || b.updated - a.updated);
}

// The pull requests that match every word typed: in the title, a label, the author, an assignee or a
// branch name, or at the start of the number. `#12` is that pull request, or while there is none the
// numbers that start so; `@name` looks at the author and assignees only.
export function search(pulls, text) {
  const words = text.toLowerCase().split(/\s+/).filter(Boolean);
  if (!words.length) return pulls;
  const exact = new Set(words.filter(w => pulls.some(i => w === `#${i.number}`)));
  return pulls.filter(i => {
    const number = String(i.number), people = [i.author, ...i.assignees].filter(Boolean).map(a => a.toLowerCase());
    const texts = [i.title, i.head, i.base, ...i.names].map(x => x.toLowerCase()).concat(people);
    return words.every(w => /^#\d+$/.test(w) ? (exact.has(w) ? w === `#${number}` : number.startsWith(w.slice(1)))
      : /^@./.test(w) ? people.some(a => a.includes(w.slice(1)))
      : number.startsWith(w) || texts.some(x => x.includes(w)));
  });
}

export const VIEWS = [
  { id: "status", label: "Status" },
  { id: "author", label: "Author" },
  { id: "priority", label: "Priority" },
  { id: "area", label: "Area" },
  { id: "type", label: "Type" },
];

// The group of what has no priority, area, type or author. Labels make lowercase ids, so none can make this one.
export const NONE = "NONE";

// Groups for a view: [{ id, title, hint?, pulls }], empty groups left out.
export function grouped(view, pulls) {
  const by = (keys, pick, title, rest) => {
    const groups = keys.map(k => ({ id: k, title: title(k), pulls: [] }));
    const other = { id: NONE, title: rest, pulls: [] };
    for (const i of pulls) {
      const ks = pick(i);
      if (!ks.length) other.pulls.push(i);
      for (const k of ks) {
        let g = groups.find(x => x.id === k);
        if (!g) groups.push(g = { id: k, title: title(k), pulls: [] });
        g.pulls.push(i);
      }
    }
    return [...groups, other].filter(g => g.pulls.length).map(g => ({ ...g, pulls: sorted(g.pulls) }));
  };
  if (view === "status") {
    const titles = { changes: "Changes requested", conflict: "Merge conflicts", failing: "Failing checks", review: "Waiting for review", approved: "Approved", draft: "Draft" };
    const order = Object.keys(titles);
    const groups = order.map(id => ({ id, title: titles[id], pulls: [] }));
    for (const i of pulls) groups.find(g => g.id === statusOf(i)).pulls.push(i);
    return groups.filter(g => g.pulls.length).map(g => ({ ...g, pulls: sorted(g.pulls) }));
  }
  if (view === "author") {
    const names = new Map();
    for (const i of pulls) {
      const login = i.author ?? NONE;
      if (!names.has(login)) names.set(login, i.author ? `@${i.author}` : "No author");
    }
    const keys = [...names.keys()].sort((a, b) => (a === NONE) - (b === NONE) || a.localeCompare(b));
    return by(keys, i => [i.author ?? NONE], k => names.get(k), "No author");
  }
  if (view === "priority") {
    return by(["P0", "P1", "P2", "P3"], i => i.priority === null ? [] : [`P${i.priority}`],
      k => ({ P0: "P0 · Urgent", P1: "P1 · High", P2: "P2 · Medium", P3: "P3 · Low" })[k], "No priority");
  }
  if (view === "area" || view === "type") {
    // Grouped case-blind (a pull request type label "Bug" and "bug" are one group), titled as first seen.
    const field = view === "area" ? "areas" : "types";
    const titles = new Map();
    for (const i of pulls) for (const x of i[field]) if (!titles.has(x.toLowerCase())) titles.set(x.toLowerCase(), x);
    const rank = k => view === "type" && TYPE_ORDER.includes(k) ? TYPE_ORDER.indexOf(k) : TYPE_ORDER.length;
    const keys = [...titles.keys()].sort((a, b) => rank(a) - rank(b) || a.localeCompare(b));
    return by(keys, i => [...new Set(i[field].map(x => x.toLowerCase()))], k => titles.get(k), view === "area" ? "No area" : "No type");
  }
  return [];
}

// A pull request as text for an agent's prompt. Anyone can open a pull request on a public repository,
// and this is pasted into a terminal: control characters go, since an escape sequence could end the
// paste early and have the rest taken as typed.
export function forAgent(repo, i) {
  const clean = s => s.replace(/\r\n?/g, "\n").replace(/[\u0000-\u0008\u000b-\u001f\u007f-\u009f]/g, "");
  return [`GitHub pull request ${repo}#${i.number}: ${clean(i.title)}\n${i.url}`, clean(i.body).trim() || "(No description.)"].join("\n\n");
}

export function ago(ms) {
  const s = Math.max(0, (Date.now() - ms) / 1000);
  if (s < 60) return "just now";
  if (s < 3600) return `${Math.floor(s / 60)}m ago`;
  if (s < 86400) return `${Math.floor(s / 3600)}h ago`;
  if (s < 86400 * 30) return `${Math.floor(s / 86400)}d ago`;
  return `${Math.floor(s / (86400 * 30))}mo ago`;
}
