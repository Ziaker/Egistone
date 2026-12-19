import json, os, glob

home = os.path.expanduser("~")
repo = r"C:\Users\zerke\OneDrive\Área de Trabalho\Z\Egistone"
out = []
out.append("# Discovery catalog - agent-skill-discovery (escopo: protótipos do bloco múmia, 2026-12-16)\n")
out.append("Platform: OpenCode (config em ~/.config/opencode com opencode.json e skills/)\n")

cfg_path = os.path.join(home, ".config", "opencode", "opencode.json")
mcp_lines = []
if os.path.isfile(cfg_path):
    try:
        cfg = json.load(open(cfg_path, encoding="utf-8"))
        mcp = cfg.get("mcp", {}) or {}
        for name, val in sorted(mcp.items()):
            typ = val.get("type", "?") if isinstance(val, dict) else "?"
            enabled = val.get("enabled", True) if isinstance(val, dict) else True
            mcp_lines.append("- `%s` (%s, enabled=%s)" % (name, typ, enabled))
    except Exception as e:
        mcp_lines.append("- erro ao ler opencode.json: %s" % e)
out.append("## MCP servers (installed config, %d)\n" % len(mcp_lines))
out.extend(mcp_lines or ["- Nenhum"])


def skill_dirs(root):
    res = []
    if not os.path.isdir(root):
        return res
    for d in sorted(os.listdir(root)):
        p = os.path.join(root, d)
        if os.path.isdir(p) and os.path.isfile(os.path.join(p, "SKILL.md")):
            res.append(d)
    return res


inst_skills = {}
for label, root in [("~/.config/opencode/skills", os.path.join(home, ".config", "opencode", "skills")),
                    ("~/.agents/skills", os.path.join(home, ".agents", "skills")),
                    ("~/.claude/skills", os.path.join(home, ".claude", "skills"))]:
    s = skill_dirs(root)
    if s:
        inst_skills[label] = s
out.append("\n## Installed skills\n")
for label, s in inst_skills.items():
    out.append("### %s (%d): " % (label, len(s)) + ", ".join(s))

repo_manifests = []
for pat in ("**/plugin.json", ".agents/agents/*", ".claude/agents/*", "AGENTS.md", "**/.mcp.json", ".mcp.json", "mcp.json"):
    repo_manifests.extend(glob.glob(os.path.join(repo, pat), recursive=True))
repo_manifests = sorted(set(os.path.relpath(p, repo) for p in repo_manifests if os.path.isfile(p)))
out.append("\n## Repository scope (Egistone)\n")
out.append("- Local agent/mcp manifests found: " + (", ".join(repo_manifests) if repo_manifests else "none"))
repo_skills = []
for root in (os.path.join(repo, ".agents", "skills"), os.path.join(repo, ".claude", "skills")):
    if os.path.isdir(root):
        for d in sorted(os.listdir(root)):
            if os.path.isfile(os.path.join(root, d, "SKILL.md")):
                repo_skills.append(d)
out.append("- Local skills (%d): " % len(set(repo_skills)) + ", ".join(sorted(set(repo_skills))))

broot = os.path.join(os.environ.get("APPDATA", ""), "Blender Foundation", "Blender", "5.2", "scripts", "addons")
badd = [d for d in ("motion_lens.py", "blender_mcp.py", "Tripo3d_Blender_Bridge") if os.path.exists(os.path.join(broot, d))]
out.append("- Blender 5.2 addons relevant: " + ", ".join(badd))

out.append("\n## Relevant installed resources used in this task\n")
out.append("- `blender-assembly` (~/.config/opencode/skills) - geometry rules (size=2, transform_apply, bounds/overlap verification, audit) applied in `tools/art/mummy_block_blender.py`.")
out.append("- `tripo-studio-mcp` (~/.agents/skills) and `agent-skill-discovery` (~/.agents/skills) - cataloged here; Tripo was verified connected (1 owned asset listed) but no credits were spent for these prototypes.")
out.append("- MCP `blender`: live Blender 5.2.2 LTS at localhost:9876; addon Motion Lens 1.0.0 (Arenamon) used for analysis + closed-loop optimization of every option's Action.")
txt = "\n".join(out) + "\n"
dest = os.path.join(repo, "docs", "art-previews", "mummy-block-2026-12-16", "discovery-catalog.md")
open(dest, "w", encoding="utf-8").write(txt)
print(txt[:2600])
