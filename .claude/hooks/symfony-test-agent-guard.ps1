# Hook PreToolUse de l'agent symfony-test-agent (déclaré dans ~/.claude/agents/symfony-test-agent.md).
#
# Rôle : filet de sécurité technique pour la règle « le code métier est en lecture seule ».
# - Edit / Write / NotebookEdit : aucune décision (flux de permissions normal) si le fichier est sous un
#   dossier tests/ ou Tests/ (hors vendor/) ou dans le répertoire temporaire ; sinon, demande de confirmation.
# - Bash / PowerShell : demande de confirmation pour composer en écriture, git en écriture, commandes
#   Doctrine qui modifient une base, et commandes d'écriture qui citent un chemin protégé.
#
# Il renvoie « ask » et jamais « deny » : la règle de l'agent autorise une modification hors tests
# après confirmation explicite de l'utilisateur. Il ne détecte pas un script (php, python, node) qui
# écrit lui-même un fichier : cette limite est documentée dans l'agent.

$ErrorActionPreference = 'Stop'
[Console]::InputEncoding = [System.Text.Encoding]::UTF8
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

function Write-Ask([string] $reason) {
    $payload = @{
        hookSpecificOutput = @{
            hookEventName            = 'PreToolUse'
            permissionDecision       = 'ask'
            permissionDecisionReason = "symfony-test-agent : $reason"
        }
    }
    [Console]::Out.Write(($payload | ConvertTo-Json -Compress -Depth 4))
    exit 0
}

try {
    $call = [Console]::In.ReadToEnd() | ConvertFrom-Json
} catch {
    Write-Ask 'entrée du hook illisible, confirmation requise.'
}

try {
    $tool = [string] $call.tool_name
    $cwd = [string] $call.cwd
    if (-not $cwd) { $cwd = (Get-Location).Path }

    if ($tool -in @('Edit', 'Write', 'NotebookEdit', 'MultiEdit')) {
        $path = [string] $call.tool_input.file_path
        if (-not $path) { $path = [string] $call.tool_input.notebook_path }
        if (-not $path) { Write-Ask "chemin du fichier introuvable pour $tool." }

        if (-not [System.IO.Path]::IsPathRooted($path)) { $path = Join-Path $cwd $path }
        $full = [System.IO.Path]::GetFullPath($path) -replace '\\', '/'

        $temp = ''
        if ($env:TEMP) { $temp = ([System.IO.Path]::GetFullPath($env:TEMP) -replace '\\', '/').TrimEnd('/') + '/' }
        if ($temp -and $full.StartsWith($temp, [System.StringComparison]::OrdinalIgnoreCase)) { exit 0 }

        if ($full -match '(?i)/vendor/') {
            Write-Ask "écriture dans vendor/ ($full). Hors périmètre des tests : confirmation explicite requise."
        }
        if ($full -match '(?i)/tests/') { exit 0 }

        Write-Ask "écriture hors d'un dossier de tests ($full). Le code métier et la configuration sont en lecture seule : confirmation explicite requise."
    }

    if ($tool -in @('Bash', 'PowerShell')) {
        $cmd = [string] $call.tool_input.command
        if (-not $cmd) { exit 0 }

        if ($cmd -match '(?i)\bcomposer(\.phar)?\s+(\S+\s+)*?(require|update|upgrade|remove|install|reinstall|bump|config|create-project|dump-autoload|dumpautoload)\b') {
            Write-Ask 'commande Composer qui modifie les dépendances, composer.json, composer.lock ou vendor/ : confirmation explicite requise.'
        }
        if ($cmd -match '(?i)\bgit\s+(-C\s+\S+\s+)?(checkout|restore|reset|clean|stash|rm|mv|apply|am|add|commit|push|pull|merge|rebase|cherry-pick|revert|switch|tag|update-index|config)\b') {
            Write-Ask "commande Git qui modifie l'arbre de travail, l'index, l'historique ou la configuration : confirmation explicite requise."
        }
        if ($cmd -match '(?i)\b(doctrine:(database|schema|migrations|fixtures):\S+|dbal:run-sql|doctrine:query:sql)\b') {
            Write-Ask 'commande Doctrine qui crée, modifie ou vide une base : vérifier que la base est dédiée aux tests et obtenir une confirmation explicite.'
        }

        $writes = '(?i)\b(Set-Content|Add-Content|Out-File|New-Item|Remove-Item|Move-Item|Copy-Item|Rename-Item|Clear-Content|Expand-Archive|WriteAllText|WriteAllBytes|WriteAllLines|AppendAllText|file_put_contents)\b' +
                  '|\b(sed|perl)\s+(-\S+\s+)*-i' +
                  '|\btee\b' +
                  '|(^|[;&|(\s])(rm|mv|cp|del|erase|copy|move|ren|rename|rmdir|rd|mkdir|md|touch|truncate|ln|dd|chmod|patch)\s' +
                  '|(?<![-=<>&\d])>{1,2}(?![=&])(?!\s*(\$null|/dev/null|NUL\b))'
        $protected = '(?i)(^|[\s"''=/\\:(])(src|config|migrations|templates|translations|public|\.github)[/\\]' +
                     '|composer\.(json|lock)' +
                     '|(^|[\s"''/\\])\.env(\.[\w.-]+)?(?![\w])' +
                     '|phpunit\.xml(\.dist)?' +
                     '|\.gitlab-ci\.yml|Jenkinsfile|bitbucket-pipelines\.yml|azure-pipelines\.yml'

        if (($cmd -match $writes) -and ($cmd -match $protected)) {
            Write-Ask "commande shell d'écriture qui cite un chemin protégé (code métier, configuration, Composer, environnement, CI) : confirmation explicite requise."
        }
        exit 0
    }

    exit 0
} catch {
    Write-Ask ("erreur du hook de protection (" + $_.Exception.Message + "), confirmation requise.")
}
