# Agent Symfony pour des tests PHP UNIT

> 🎯 **Pourquoi cet agent ?** Des tests absents ou écrits au mauvais niveau rendent un projet Symfony risqué à faire évoluer. Cet agent aide à les écrire au bon niveau, sans toucher au code métier.
>
> Présenté sur mon [portfolio](https://lucas-dentz-portfolio.vercel.app).

Un agent [Claude Code](https://code.claude.com/docs) spécialisé dans la **stratégie de tests Symfony / PHPUnit**, accompagné de quatre Skills de référence technique et d'un hook qui protège le code métier.

L'agent analyse un projet Symfony existant, inventorie ce qui est testé ou non, choisit le bon niveau de test pour chaque comportement, génère les tests, les exécute, puis en fait une revue critique. Il ne modifie jamais le code métier.

## Problème résolu

Sur un projet Symfony existant, les tests manquent, ou ils sont écrits au mauvais niveau : trop de doublures, trop couplés à l'implémentation, ou lents parce que tout passe par la base. L'agent choisit le niveau de test adapté à chaque comportement, écrit les tests, les exécute et les critique, sans jamais toucher au code métier.

## Contenu du dépôt

```
.claude/
├── agents/
│   └── symfony-test-agent.md          # L'agent : mission, méthode de travail, règles de sécurité
├── skills/
│   ├── phpunit/SKILL.md               # Syntaxe PHPUnit 9 à 13, assertions, exceptions, doublures, isolation, mutation testing mental
│   ├── symfony/SKILL.md               # Architecture Symfony 5.4 à 8, choix TestCase / KernelTestCase / WebTestCase
│   ├── doctrine/SKILL.md              # Doctrine ORM 2/3 et DBAL 3/4 : persistance, relations, listeners, base de test
│   └── mocking/SKILL.md               # Choix des doublures, isolation, SDK externes legacy (Stripe, Mailjet…)
└── hooks/
    └── symfony-test-agent-guard.ps1   # Hook PreToolUse : confirmation obligatoire avant toute écriture hors des tests
```

**Répartition des rôles.** L'agent définit la **méthode de travail** ; les Skills apportent les **connaissances techniques** et sont chargées à la demande, selon la classe analysée.

| Skill | Quand l'agent le charge |
|---|---|
| `symfony` | analyser un projet, comprendre le rôle d'une classe, choisir `TestCase`, `KernelTestCase` ou `WebTestCase` |
| `phpunit` | écrire ou relire un test : assertions, exceptions, data providers, doublures, isolation |
| `doctrine` | entités, repositories, requêtes, transactions : test unitaire avec doublures ou intégration avec vraie base |
| `mocking` | décider quoi doubler, choisir mock, stub, spy ou fake, isoler un SDK externe |

## Ce que fait l'agent

1. **État Git initial** : branche, `HEAD`, fichiers modifiés et non suivis.
2. **Reconnaissance du projet** : versions autorisées par Composer, réellement installées (`composer.lock`, `composer show`, `vendor/bin/phpunit --version`) et réellement vérifiées ; projets sans `composer.lock` ; monorepos et leurs suites ; CI ; infrastructure de test (base dédiée, services externes neutralisés).
3. **Inventaire et matrice de couverture** : classes testées, partiellement testées ou non testées, en lisant réellement les tests existants.
4. **Analyse** : cas nominaux, limites, erreurs, utilisateurs non autorisés, exceptions des dépendances (propagées, transformées, interceptées), arguments transmis aux dépendances.
5. **Plan de test** : chaque comportement est classé conforme, suspect ou ambigu. **Un bug n'est jamais figé dans un test.**
6. **Écriture** au bon niveau :
   - **unitaire** (`TestCase`) pour une règle isolée, sans aucune ressource externe ;
   - **intégration** (`KernelTestCase`) pour les repositories, le mapping, les relations après `flush()` ;
   - **fonctionnel** (`WebTestCase`) pour les routes, formulaires, autorisations et parcours utilisateurs.
7. **Exécution** ciblée, puis de la suite concernée, en ordre aléatoire et inverse pour détecter les contaminations ; contrôle Git après exécution.
8. **Auto-revue** et **mutation testing mental** (mutations tuées, survivantes, équivalentes, hors périmètre), sans jamais présenter une mutation raisonnée comme exécutée.
9. **Compte rendu** qui distingue tests générés, exécutés, réussis, échoués et non exécutés.

## Protection du code métier

Les consignes écrites ne suffisent pas à protéger un dépôt. L'agent déclare donc dans son en-tête un **hook `PreToolUse`** qui ne s'applique qu'à lui :

```yaml
hooks:
  PreToolUse:
    - matcher: "Edit|Write|NotebookEdit|Bash|PowerShell"
      hooks:
        - type: command
          command: "powershell.exe"
          args: ["-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "C:/Users/<utilisateur>/.claude/hooks/symfony-test-agent-guard.ps1"]
          timeout: 20
          onFailure: "block"
```

Le script `symfony-test-agent-guard.ps1` demande une **confirmation explicite** à l'utilisateur :

- pour toute écriture par `Edit`, `Write` ou `NotebookEdit` hors d'un dossier `tests/` ou `Tests/`, ou dans `vendor/` (le répertoire temporaire reste autorisé) ;
- pour les commandes shell qui écrivent dans un chemin protégé : `src/`, `config/`, `migrations/`, `templates/`, `composer.json`, `composer.lock`, `.env*`, `phpunit.xml*`, workflows CI ;
- pour `composer` en écriture (`install`, `update`, `require`…), `git` en écriture (`checkout`, `reset`, `commit`, `push`…) et les commandes Doctrine qui modifient une base.

Il renvoie « demander » et non « refuser » : la règle de l'agent autorise une modification hors des tests **après accord explicite**. Si le hook échoue ou dépasse son délai, l'action est bloquée (`onFailure: "block"`).

**Limites connues.**

- Un script (PHP, Python, Node) qui écrit lui-même un fichier n'est pas détecté. La documentation de Claude Code confirme cette limite pour toutes les règles de permission. La règle écrite de l'agent reste alors la seule barrière.
- La détection des commandes shell repose sur des expressions régulières : elle peut demander une confirmation à tort, ou en laisser passer certaines.
- Le chemin du script est absolu dans l'en-tête de l'agent : il faut l'adapter à chaque machine.

## Installation

### Prérequis

- Claude Code avec la prise en charge des hooks dans l'en-tête des agents et du champ `onFailure` (version récente).
- Windows avec PowerShell 5.1 ou plus pour le hook. Sur macOS ou Linux, le script doit être adapté (par exemple en `pwsh` ou en shell).

### Installation globale (tous les projets)

Copier le contenu de `.claude/` dans le dossier de configuration de Claude Code de l'utilisateur :

```powershell
Copy-Item -Recurse -Force .\.claude\agents  "$env:USERPROFILE\.claude\"
Copy-Item -Recurse -Force .\.claude\skills  "$env:USERPROFILE\.claude\"
Copy-Item -Recurse -Force .\.claude\hooks   "$env:USERPROFILE\.claude\"
```

Puis adapter le chemin du script dans l'en-tête de `agents/symfony-test-agent.md` (`C:/Users/<utilisateur>/.claude/hooks/symfony-test-agent-guard.ps1`).

### Installation dans un seul projet

Copier `.claude/` à la racine du projet. Attention : un agent défini dans le projet **remplace** l'agent global du même nom. Garder une seule copie à jour évite les divergences.

Ouvrir une **nouvelle session** Claude Code après l'installation pour que l'agent, ses Skills et son hook soient chargés.

## Utilisation

Dans Claude Code, demander explicitement l'agent, par exemple :

```
Utilise l'agent symfony-test-agent pour inventorier la couverture de src/Service
et générer les tests manquants.
```

L'agent présente un plan et pose ses questions métier avant d'écrire les tests ambigus. Il demande confirmation avant toute action risquée : installation Composer, création de base de test, modification hors du dossier de tests.

## Vérifier le hook

Le hook peut être testé sans lancer l'agent, en lui envoyant une entrée simulée :

```powershell
'{"tool_name":"Edit","cwd":"C:/projet","tool_input":{"file_path":"src/Service/Foo.php"}}' |
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.claude\hooks\symfony-test-agent-guard.ps1
# → {"hookSpecificOutput":{"permissionDecision":"ask", ...}}

'{"tool_name":"Write","cwd":"C:/projet","tool_input":{"file_path":"tests/Unit/FooTest.php"}}' |
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.claude\hooks\symfony-test-agent-guard.ps1
# → aucune sortie : flux de permissions normal
```

## Sécurité et permissions

- **Outils autorisés** (en-tête de l'agent) : `Read`, `Grep`, `Glob`, `Write`, `Edit`, `Bash`, `PowerShell`, `Skill`. L'agent peut donc écrire et exécuter des commandes : la protection repose sur le hook décrit plus haut et sur ses règles écrites.
- **Aucun secret dans ce dépôt.** Le chemin du hook dans l'en-tête de l'agent est un modèle (`C:/Users/<utilisateur>/…`) à adapter à votre machine.
- Les tests sont exécutés sur le projet de l'utilisateur : utiliser une base de test dédiée, jamais une base de production.

## Tests et limites connues

- **Aucun test automatisé ni scénario de validation de l'agent n'est versionné dans ce dépôt.** Le comportement de l'agent (choix du niveau de test, qualité des tests générés) n'est donc pas démontré ici ; il dépend du modèle et du projet analysé.
- Seul le hook peut être vérifié à la main, avec les deux commandes de la section « Vérifier le hook ».
- Limites du hook : voir « Protection du code métier ». Il est écrit pour Windows et PowerShell ; sur macOS ou Linux, il doit être adapté.
- Les Skills décrivent PHPUnit 9 à 13, Symfony 5.4 à 8 et Doctrine ORM 2/3 : sur une version plus récente, l'agent doit vérifier le comportement réel dans `vendor/`.

## Versions couvertes

| Outil | Versions documentées |
|---|---|
| PHPUnit | 9 à 13 (différences signalées section par section) |
| Symfony | 5.4 à 8 |
| Doctrine ORM / DBAL | ORM 2.x et 3.x, DBAL 3.x et 4.x |

Les Skills demandent toujours de vérifier la version **réellement installée** et de lire le comportement des dépendances dans `vendor/` plutôt que de se fier à la mémoire.
