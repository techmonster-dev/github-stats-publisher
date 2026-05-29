<#
.SYNOPSIS
    GitHub Stats Publisher — generates a privacy-preserving developer activity profile
    and publishes it to a public GitHub repo you control.

.DESCRIPTION
    Reads your GitHub activity via the GitHub GraphQL API (using your own gh CLI auth —
    NOT a TechMonster account) and generates a clean README.md with stats like:

        - Total contributions over the past year
        - Longest contribution streak
        - Language breakdown (from public repos)
        - PR merge rate
        - Peak activity month
        - Years active on GitHub

    PRIVACY GUARANTEES:
        - Private repo names are NEVER revealed — only contribution counts
        - Org names are NEVER revealed
        - Commit messages are NEVER fetched
        - Code is NEVER read
        - Public repo names shown ONLY if you pass -IncludePublicRepos

    The generated profile is published to a repo YOU own and control.
    TechMonster has no access to your output repo.

.PARAMETER GithubUsername     Your GitHub username (required).
.PARAMETER OutputRepo         "owner/repo" to publish to — you must own this repo.
                              If not provided, stats are written to -OutputFile or printed.
.PARAMETER OutputFile         Write the generated README to a local file instead of pushing.
.PARAMETER LookbackDays       How many days of history to include (default: 365).
.PARAMETER IncludePublicRepos If set, lists public repos you've contributed to by name.
.PARAMETER DryRun             Print the generated README without pushing or writing.

.EXAMPLE
    # Print stats to the terminal
    .\Publish-GithubStats.ps1 -GithubUsername yourname -DryRun

    # Save to a local file first, inspect, then publish
    .\Publish-GithubStats.ps1 -GithubUsername yourname -OutputFile .\preview.md
    .\Publish-GithubStats.ps1 -GithubUsername yourname -OutputRepo "yourname/dev-stats"

.NOTES
    Requirements:
        - PowerShell 7+
        - GitHub CLI (gh) installed and authenticated: gh auth login
        - A public repo to publish to (create one at github.com/new)
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $GithubUsername,
    [string] $OutputRepo,
    [string] $OutputFile,
    [int]    $LookbackDays = 365,
    [switch] $IncludePublicRepos,
    [switch] $DryRun
)

$ErrorActionPreference = 'Stop'

# ── helpers ───────────────────────────────────────────────────────────────────

function Invoke-GhGraphQL([string]$Query, [hashtable]$Variables = @{}) {
    $varArgs = @()
    foreach ($k in $Variables.Keys) { $varArgs += @('-f', "$k=$($Variables[$k])") }
    $ErrorActionPreference = 'SilentlyContinue'
    $raw = gh api graphql -f query=$Query @varArgs 2>$null
    $ErrorActionPreference = 'Stop'
    if (-not $raw) { return $null }
    try { return ($raw | ConvertFrom-Json).data } catch { return $null }
}

function Get-GhRestJson([string]$Path) {
    $ErrorActionPreference = 'SilentlyContinue'
    $raw = gh api $Path 2>$null
    $ErrorActionPreference = 'Stop'
    if (-not $raw) { return $null }
    try { return $raw | ConvertFrom-Json } catch { return $null }
}

function Build-TextBar([int]$Pct, [int]$Width = 20) {
    $filled = [int][math]::Round($Pct / 100 * $Width)
    return ('█' * $filled) + ('░' * ($Width - $filled))
}

# ── collect data ──────────────────────────────────────────────────────────────

Write-Host "Collecting GitHub stats for $GithubUsername ..." -ForegroundColor Cyan

# 1. Contribution calendar + PR stats (no repo names returned)
$contribQuery = @'
query($login: String!) {
  user(login: $login) {
    createdAt
    contributionsCollection {
      totalCommitContributions
      totalPullRequestContributions
      totalPullRequestReviewContributions
      totalIssueContributions
      contributionCalendar {
        totalContributions
        weeks {
          contributionDays {
            contributionCount
            date
          }
        }
      }
    }
    pullRequests(states: MERGED) { totalCount }
    pullRequestsOpened: pullRequests { totalCount }
  }
}
'@

$data = Invoke-GhGraphQL -Query $contribQuery -Variables @{ login = $GithubUsername }
if (-not $data -or -not $data.user) {
    Write-Error "Could not fetch GitHub data for '$GithubUsername'. Is gh CLI authenticated? Run: gh auth login"
    exit 1
}

$user           = $data.user
$createdAt      = [DateTime]::Parse($user.createdAt)
$yearsActive    = [int][math]::Floor(([DateTime]::UtcNow - $createdAt).TotalDays / 365.25)
$totalContribs  = $user.contributionsCollection.contributionCalendar.totalContributions
$totalCommits   = $user.contributionsCollection.totalCommitContributions
$totalPRs       = $user.contributionsCollection.totalPullRequestContributions
$totalReviews   = $user.contributionsCollection.totalPullRequestReviewContributions
$totalIssues    = $user.contributionsCollection.totalIssueContributions
$mergedPRs      = $user.pullRequests.totalCount
$openedPRs      = $user.pullRequestsOpened.totalCount
$prMergeRate    = if ($openedPRs -gt 0) { [int][math]::Round($mergedPRs / $openedPRs * 100) } else { 0 }

# 2. Streak + peak month from contribution calendar (pure activity data, no repo names)
$allDays = @($user.contributionsCollection.contributionCalendar.weeks | ForEach-Object { $_.contributionDays }) | Sort-Object date

$streak = 0; $maxStreak = 0; $currentStreak = 0
$monthTotals = @{}
foreach ($day in $allDays) {
    $m = [DateTime]::Parse($day.date).ToString('yyyy-MM')
    if (-not $monthTotals[$m]) { $monthTotals[$m] = 0 }
    $monthTotals[$m] += $day.contributionCount
    if ($day.contributionCount -gt 0) {
        $currentStreak++
        if ($currentStreak -gt $maxStreak) { $maxStreak = $currentStreak }
    } else {
        $currentStreak = 0
    }
}
$peakMonth     = ($monthTotals.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 1)
$peakMonthStr  = if ($peakMonth) { "$($peakMonth.Key) ($($peakMonth.Value) contributions)" } else { 'N/A' }

# 3. Language breakdown from PUBLIC repos only (names only used for API call, not displayed)
Write-Host "  Fetching language data from public repos ..." -ForegroundColor DarkGray
$publicRepos = @(Get-GhRestJson "users/$GithubUsername/repos?type=public&per_page=100&sort=pushed")
$langTotals  = @{}
$repoNames   = @()
foreach ($repo in ($publicRepos | Where-Object { -not $_.fork } | Select-Object -First 20)) {
    $repoNames += $repo.full_name
    $langs = Get-GhRestJson "repos/$($repo.full_name)/languages"
    if ($langs) {
        foreach ($prop in $langs.PSObject.Properties) {
            if (-not $langTotals[$prop.Name]) { $langTotals[$prop.Name] = 0 }
            $langTotals[$prop.Name] += $prop.Value
        }
    }
}
$totalLangBytes = ($langTotals.Values | Measure-Object -Sum).Sum
$topLangs = @($langTotals.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 6 | ForEach-Object {
    $pct = if ($totalLangBytes -gt 0) { [int][math]::Round($_.Value / $totalLangBytes * 100) } else { 0 }
    [PSCustomObject]@{ Name = $_.Key; Pct = $pct }
})

Write-Host "  Data collected." -ForegroundColor DarkGray

# ── build README ──────────────────────────────────────────────────────────────

$generatedAt = (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd')
$lookbackLabel = if ($LookbackDays -ge 365) { "last 12 months" } else { "last $LookbackDays days" }

# Language bar chart
$langChart = ''
foreach ($l in $topLangs) {
    $bar = Build-TextBar -Pct $l.Pct -Width 25
    $langChart += "``$($l.Name)``  $bar  $($l.Pct)%`n"
}
if (-not $langChart) { $langChart = "_No public language data available._`n" }

# Public repos section (opt-in)
$publicReposSection = ''
if ($IncludePublicRepos -and $repoNames.Count -gt 0) {
    $publicReposSection = "## Public Repositories`n`n"
    foreach ($r in ($repoNames | Select-Object -First 10)) {
        $publicReposSection += "- [$r](https://github.com/$r)`n"
    }
    $publicReposSection += "`n"
}

$readme = @"
# $GithubUsername — GitHub Activity Stats

> Auto-generated profile · Last updated $generatedAt · Covers $lookbackLabel

## Activity at a Glance

| | |
|---|---|
| **Total Contributions** | $totalContribs |
| **Commits** | $totalCommits |
| **Pull Requests** | $totalPRs opened  ·  $mergedPRs merged  ·  $prMergeRate% merge rate |
| **Code Reviews** | $totalReviews |
| **Issues** | $totalIssues |
| **Longest Streak** | $maxStreak days |
| **Peak Month** | $peakMonthStr |
| **Active Since** | $($createdAt.Year) ($yearsActive year$(if($yearsActive -ne 1){'s'}) on GitHub) |

## Languages (public repos)

$langChart
$publicReposSection## Privacy

This profile was generated from **public GitHub data only** using the
[TechMonster GitHub Stats Publisher](https://github.com/techmonster-dev/github-stats-publisher).

- Private repository names are **never** revealed
- Organisation memberships are **never** revealed
- Commit messages and code are **never** read
- Contribution counts may include private activity (GitHub reports totals only)

---

*Generated with [github-stats-publisher](https://github.com/techmonster-dev/github-stats-publisher) by TechMonster*
"@

# ── output ────────────────────────────────────────────────────────────────────

if ($DryRun) {
    Write-Host "`n--- Generated README.md ---`n" -ForegroundColor Yellow
    Write-Host $readme
    Write-Host "`n--- End of preview ---" -ForegroundColor Yellow
    exit 0
}

if ($OutputFile) {
    Set-Content -Path $OutputFile -Value $readme -Encoding UTF8
    Write-Host "Written to $OutputFile" -ForegroundColor Green
}

if ($OutputRepo) {
    # Push to the user's own repo via the GitHub contents API
    $b64 = [System.Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($readme))
    $ErrorActionPreference = 'SilentlyContinue'
    $existing = gh api "repos/$OutputRepo/contents/README.md" 2>$null
    $ErrorActionPreference = 'Stop'
    $ghArgs = @('api', '-X', 'PUT', "repos/$OutputRepo/contents/README.md",
                '-f', "message=Stats update: $generatedAt",
                '-f', "content=$b64",
                '-f', 'branch=main')
    if ($existing) {
        try { $sha = ($existing | ConvertFrom-Json).sha; if ($sha) { $ghArgs += @('-f', "sha=$sha") } } catch {}
    }
    $ErrorActionPreference = 'SilentlyContinue'
    $out = & gh @ghArgs 2>&1; $code = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    if ($code -ne 0) {
        Write-Error "Failed to push to $OutputRepo : $out"
        exit 1
    }
    Write-Host "Published to https://github.com/$OutputRepo" -ForegroundColor Green
}

if (-not $OutputFile -and -not $OutputRepo) {
    Write-Host $readme
    Write-Host "`nTip: use -OutputRepo owner/repo to publish, or -OutputFile path to save locally." -ForegroundColor DarkGray
}
