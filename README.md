# GitHub Stats Publisher

> A privacy-preserving GitHub activity profile generator — brought to you by [TechMonster](https://techmonster.dev)

Generate a clean, honest developer profile from your GitHub activity and publish it to a public repo you control — without revealing private repo names, org memberships, or code.

## What It Shows

| Stat | Privacy |
|---|---|
| Total contributions (commits, PRs, reviews, issues) | ✅ Aggregate count only |
| Longest contribution streak | ✅ No repo context |
| Language breakdown | ✅ From public repos only |
| PR merge rate | ✅ Count only |
| Peak activity month | ✅ Contribution counts only |
| Years active on GitHub | ✅ Account creation date only |
| Public repos (opt-in) | ⚙️ Shown only with `-IncludePublicRepos` |

**Never revealed:** private repo names, org names, commit messages, code, private PR titles.

## Requirements

- PowerShell 7+
- [GitHub CLI](https://cli.github.com/) installed and authenticated (`gh auth login`)
- A public repo you own to publish to (create one at github.com/new)

## Quick Start

```powershell
# 1. Clone this repo (one-time setup)
gh repo clone techmonster-dev/github-stats-publisher
cd github-stats-publisher

# 2. Preview your stats (no changes made)
.\Publish-GithubStats.ps1 -GithubUsername yourname -DryRun

# 3. Save to a file to review before publishing
.\Publish-GithubStats.ps1 -GithubUsername yourname -OutputFile .\preview.md

# 4. Publish to your own public repo
.\Publish-GithubStats.ps1 -GithubUsername yourname -OutputRepo "yourname/dev-stats"
```

The published repo (`github.com/yourname/dev-stats`) is the link you put on your resume.

## Options

| Parameter | Description |
|---|---|
| `-GithubUsername` | Your GitHub username (required) |
| `-OutputRepo` | `owner/repo` to publish to — you must own this repo |
| `-OutputFile` | Write README to a local file instead of pushing |
| `-LookbackDays` | Days of history to include (default: 365) |
| `-IncludePublicRepos` | Also list names of public repos you've contributed to |
| `-DryRun` | Print the generated README without pushing or writing |

## Example Output

```
# yourname — GitHub Activity Stats

> Auto-generated profile · Last updated 2026-05-29 · Covers last 12 months

## Activity at a Glance

| | |
|---|---|
| **Total Contributions** | 847 |
| **Commits**             | 634 |
| **Pull Requests**       | 48 opened · 43 merged · 89% merge rate |
| **Code Reviews**        | 31 |
| **Longest Streak**      | 23 days |
| **Peak Month**          | 2026-03 (124 contributions) |
| **Active Since**        | 2023 (3 years on GitHub) |

## Languages (public repos)

`JavaScript`  █████████████░░░░░░░░░░░░  52%
`TypeScript`  ████████░░░░░░░░░░░░░░░░░  31%
`CSS`         ████░░░░░░░░░░░░░░░░░░░░░  17%
```

## TechMonster Students

If you're enrolled in a TechMonster cohort, you also have a **verified achievement profile**
maintained by the TechMonster coaching engine — a tamper-proof public record of your reviewed
and verified project work.

Your instructor will share that link with you. This stats publisher is a complementary tool
for showing your broader GitHub activity alongside your verified track record.

---

Built by **TechMonster** — a coaching program where developers build real projects across tracks spanning frontend, backend, full-stack, AI, and more. Every submission gets AI code review, and developers have to explain their own work before anything counts as done. No shortcuts, no generated code nobody understands. → https://techmonster.dev

---

*Issues welcome*
