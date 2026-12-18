// The tab's editor, as a terminal pane running nvim. Files, Search, Git, Diff, Go to File and
// Ctrl-clicked paths publish `nvim-editor.open` ({ tab, path?, on?, select?, keep? }); this mod
// keeps one nvim pane per tab, listening on a socket, and sends later opens through nvim's RPC.
// A file on another machine falls back to the file-editor mod pane, which can reach it.

import { View, div } from "gpui-kit";
import { shared, setShared, panes, focused, run, exec, appHome, notify, checking, nextCommand } from "herdr";
import { mkdir, unlink } from "fs/promises";

const OPEN = "nvim-editor.open";
const PANES = "nvim-editor.panes";
const SHOWN = "file-editor.shown";
const NAME = "nvim";

const dir = () => `${appHome()}/data/nvim-editor`;
const socketOf = (tab) => `${dir()}/${tab.replace(/[^a-zA-Z0-9_-]/g, "_")}.sock`;

function savedPanes() {
  const p = shared(PANES);
  return p && typeof p === "object" ? p : {};
}

function setPane(tab, pane) {
  const all = { ...savedPanes() };
  if (pane) all[tab] = pane;
  else delete all[tab];
  setShared(PANES, all);
}

function editorPane(tab) {
  const id = savedPanes()[tab];
  const live = panes();
  const byId = id ? live.find((p) => p.pane === id && p.tab === tab && p.terminal) : null;
  return byId ?? live.find((p) => p.tab === tab && p.name === NAME && p.terminal) ?? null;
}

function publishShown(tab, req) {
  const all = { ...(shared(SHOWN) ?? {}) };
  if (typeof req.path === "string") all[tab] = { path: req.path, on: req.on ?? null };
  else delete all[tab];
  setShared(SHOWN, all);
}

// Opens `path` in the running nvim and moves the cursor to `select`. Keeps trying briefly while a
// just-started nvim creates its socket.
async function sendToServer(cx, socket, path, select) {
  for (let i = 0; i < 15; i++) {
    const r = await exec("nvim", ["--server", socket, "--remote", path], { timeout: 4000 }).catch(() => null);
    if (r && r.code === 0) {
      if (select && Number(select.line) > 0) {
        const line = Math.max(1, Math.round(Number(select.line)));
        const col = Math.max(0, Math.round(Number(select.start) || 0));
        const expr = `luaeval("vim.api.nvim_win_set_cursor(0, _A)", [${line}, ${col}])`;
        await exec("nvim", ["--server", socket, "--remote-expr", expr], { timeout: 4000 }).catch(() => {});
      }
      return true;
    }
    await cx.sleep(150);
  }
  return false;
}

export default class NvimEditor extends View {
  init(_props, cx) {
    this.seen = null;
    this.queue = [];
    this.draining = false;
    if (checking()) return;
    cx.spawn(async (cx) => {
      for (;;) {
        const command = await nextCommand();
        if (command === "open") {
          const tab = focused()?.tab;
          if (tab) setShared(OPEN, { tab, at: Date.now() });
        }
      }
    });
  }

  render(cx) {
    if (!checking()) {
      const req = shared(OPEN);
      if (req && typeof req === "object" && typeof req.tab === "string" && req.at !== this.seen) {
        this.seen = req.at;
        this.queue.push(req);
        if (!this.draining) {
          this.draining = true;
          cx.spawn(async (cx) => {
            await cx.sleep(0);
            while (this.queue.length) {
              const next = this.queue.shift();
              try { await this.handle(next, cx); } catch (e) { console.log(`nvim-editor: ${e?.message ?? e}`); }
            }
            this.draining = false;
          });
        }
      }
    }
    return div().size_0();
  }

  async handle(req, cx) {
    const tab = req.tab;
    const tabPanes = panes().filter((p) => p.tab === tab);
    if (!tabPanes.length) return;
    // Another machine's file: the in-app editor can read and save it over ssh.
    if (req.on) {
      const existing = tabPanes.find((p) => p.mod === "file-editor");
      const beside = tabPanes.find((p) => p.pane === focused()?.pane) ?? tabPanes.find((p) => p.focused) ?? tabPanes[0];
      setShared("file-editor.open", { ...req });
      if (existing) { if (!req.keep) run("pane.focus", { pane: existing.pane }); }
      else run("pane.split", { pane: beside.pane, direction: "right", mod: "file-editor", props: { tab } });
      return;
    }
    const pane = editorPane(tab);
    if (pane) {
      if (typeof req.path === "string") {
        const ok = await sendToServer(cx, socketOf(tab), req.path, req.select);
        if (!ok) {
          notify({ title: "nvim editor", body: "nvim did not answer on this tab's socket.", level: "warning" });
          return;
        }
      }
      publishShown(tab, req);
      if (!req.keep) run("pane.focus", { pane: pane.pane });
      this.closeLegacy(tab);
      return;
    }
    await this.create(tab, tabPanes, req, cx);
  }

  async create(tab, tabPanes, req, cx) {
    const current = tabPanes.filter((p) => p.mod !== "file-editor");
    const beside = current.find((p) => p.pane === focused()?.pane) ?? current.find((p) => p.focused)
      ?? current[0] ?? tabPanes.find((p) => p.focused) ?? tabPanes[0];
    if (!beside) return;
    await mkdir(dir(), { recursive: true });
    const socket = socketOf(tab);
    await unlink(socket).catch(() => {});
    const args = ["nvim", "--listen", socket];
    if (typeof req.path === "string") {
      if (req.select && Number(req.select.line) > 0) {
        const line = Math.max(1, Math.round(Number(req.select.line)));
        const col = Math.max(0, Math.round(Number(req.select.start) || 0)) + 1;
        args.push(`+call cursor(${line}, ${col})`);
      }
      args.push("--", req.path);
    }
    const before = new Set(tabPanes.map((p) => p.pane));
    run("pane.split", { pane: beside.pane, direction: "right", argv: args });
    let created = null;
    for (let i = 0; i < 80 && !created; i++) {
      await cx.sleep(50);
      created = panes().find((p) => p.tab === tab && p.terminal && !before.has(p.pane)) ?? null;
    }
    if (!created) {
      notify({ title: "nvim editor", body: "The nvim pane did not appear.", level: "warning" });
      return;
    }
    setPane(tab, created.pane);
    if (!created.name) run("pane.rename", { pane: created.pane, name: NAME });
    publishShown(tab, req);
    this.closeLegacy(tab);
    if (!req.keep) run("pane.focus", { pane: created.pane });
  }

  // The in-app File Editor pane from before this mod is no longer used; replace it.
  closeLegacy(tab) {
    const here = panes().filter((p) => p.tab === tab);
    if (here.length < 2) return;
    for (const p of here) if (p.mod === "file-editor") run("pane.close", { pane: p.pane });
  }
}
