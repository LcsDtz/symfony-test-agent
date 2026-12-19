---
name: symfony
description: Référence technique sur l'architecture Symfony appliquée aux tests PHPUnit. À utiliser pour analyser un projet Symfony avant d'écrire des tests (version, structure, conventions), comprendre le rôle d'une classe (service, contrôleur, repository Doctrine, subscriber, handler Messenger, client HTTP, envoi d'e-mail, logger) et ses dépendances injectées, choisir entre test unitaire (TestCase), test d'intégration (KernelTestCase) et test fonctionnel (WebTestCase), ou décider quoi doubler et quoi garder réel. Couvre Symfony 5.4 à 8. Complète la Skill phpunit, qui reste la référence pour la syntaxe PHPUnit (assertions, mocks, stubs, data providers).
---

# Symfony : architecture et stratégie de test

Cette référence explique ce qui est propre à Symfony quand on écrit des tests : comment le projet est organisé, ce que fait chaque type de classe, et quel type de test lui convient.

**Lien avec la Skill `phpunit`.** La syntaxe PHPUnit (assertions, `createStub()`, `createMock()`, `expects()`, `with()`, data providers, nommage, détection des tests fragiles) est traitée dans la Skill `phpunit`. Elle n'est pas répétée ici. Les exemples ci-dessous l'utilisent sans la réexpliquer.

Chaque notion suit le même plan : **explication**, **exemple**, **quand l'utiliser**, **erreurs fréquentes**.

---

## 1. Reconnaissance du projet

**Règle de base : ne jamais supposer une version ni une architecture.** La syntaxe, les classes disponibles et l'organisation des dossiers varient d'un projet à l'autre. Tout se vérifie avant d'écrire un test.

### 1.1 Identifier les versions

| Où regarder                               | Ce qu'on y trouve                                                                                                        |
| ----------------------------------------- | ------------------------------------------------------------------------------------------------------------------------ |
| `composer.json` → `extra.symfony.require` | Version visée par Symfony Flex (ex. `"7.3.*"`)                                                                           |
| `composer.json` → `require`               | Contraintes sur `symfony/framework-bundle`, `php`, `doctrine/orm`…                                                       |
| `composer.lock`                           | **Versions réellement installées.** Chercher `"name": "symfony/framework-bundle"`, `"phpunit/phpunit"`, `"doctrine/orm"` |
| `php bin/console --version`               | Version du noyau en cours d'exécution                                                                                    |
| `config/bundles.php`                      | Bundles actifs (Doctrine, Security, Messenger, Twig, bundles de test…)                                                   |

`composer.json` donne des contraintes, `composer.lock` donne la vérité. En cas d'écart, se fier à `composer.lock`.

`composer.lock` donne les versions, pas le **comportement**. Quand une valeur attendue dépend du comportement interne d'une méthode Symfony (valeurs par défaut, normalisations, exceptions, effets de bord), le lire dans `vendor/symfony/<composant>/` pour la version installée, et citer `fichier:ligne`. Sans `vendor/`, marquer l'attente « non vérifiée ». Ne pas généraliser à d'autres versions un comportement observé dans une seule.

### 1.2 Repères de versions

|                                              | Symfony 5.4                                                                                                                  | Symfony 6.4                                                                                                                                                                           | Symfony 7.x                                                                                                                                                                        | Symfony 8.x                                                                                                                                                                                                                                                                                                  |
| -------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| PHP minimum                                  | 7.2.5                                                                                                                        | 8.1                                                                                                                                                                                   | 8.2                                                                                                                                                                                | 8.4                                                                                                                                                                                                                                                                                                          |
| Accès au conteneur de test                   | `static::getContainer()` (depuis 5.3 ; `self::$container` avant)                                                             | `static::getContainer()`                                                                                                                                                              | `static::getContainer()`                                                                                                                                                           | `static::getContainer()`                                                                                                                                                                                                                                                                                     |
| Routes et métadonnées                        | Annotations PHPDoc et attributs PHP disponibles ; namespace `Routing\Annotation\Route`                                       | Annotations PHPDoc encore disponibles mais **dépréciées depuis 6.4** ; attributs PHP recommandés ; namespace `Routing\Attribute\Route` disponible, ancien alias `Annotation` conservé | Annotations PHPDoc **supprimées** ; attributs PHP utilisables pour déclarer les routes dans les contrôleurs ; formats YAML et PHP disponibles ; format XML **déprécié depuis 7.4** | Annotations PHPDoc **supprimées** ; format XML **supprimé** ; attributs PHP, YAML et PHP disponibles ; alias `Annotation` supprimés : importer depuis `Routing\Attribute\Route`                                                                                                                              |
| Paramètre de contrôleur typé avec une entité | Résolution automatique possible selon les conventions et la configuration du projet (bundles installés, paramètres de route) | Résolution automatique possible selon les conventions et la configuration du projet                                                                                                   | Résolution automatique possible selon les conventions et la configuration du projet                                                                                                | Résolution par la clé primaire via `{id}` toujours automatique par défaut ; le **mapping automatique des autres paramètres de route vers les propriétés de l'entité a changé** : utiliser `#[MapEntity]` ou un mapping explicite `{param:argument}` (ex. `{slug:product}`) lorsque ce mapping est nécessaire |

Ce tableau ne liste que les différences qui changent la façon d'écrire ou de lire un test. Pour toute autre fonctionnalité, vérifier dans la documentation de la version installée qu'elle existe avant de l'utiliser.

### 1.3 Repérer l'organisation et les conventions

À lire avant d'écrire le premier test :

- **Configuration des tests** : `phpunit.xml.dist` ou `phpunit.xml` (suites, variable `KERNEL_CLASS`, bootstrap), `tests/bootstrap.php`, `.env.test`.
- **Lanceur** : `vendor/bin/phpunit` ou `bin/phpunit` (projets plus anciens basés sur `symfony/phpunit-bridge`). Utiliser celui du projet.
- **Arborescence des tests** : `tests/Unit` / `tests/Integration` / `tests/Functional`, ou un miroir direct de `src/` (`tests/Service`, `tests/Controller`). Placer les nouveaux tests au même endroit que les existants.
- **Organisation du code** : la structure par défaut (`src/Controller`, `src/Entity`, `src/Repository`, `src/Service`…) n'est pas universelle. Beaucoup de projets sont organisés par domaine (`src/Billing/Domain`, `src/Billing/Infrastructure`), en architecture hexagonale, ou avec d'anciens bundles (`src/AppBundle`). Les namespaces se lisent dans `composer.json` → `autoload.psr-4`.
- **Outils de test déjà installés** : `dama/doctrine-test-bundle`, `doctrine/doctrine-fixtures-bundle`, `zenstruck/foundry`, `symfony/browser-kit`, `symfony/css-selector`… Ils influencent la façon d'écrire les tests d'intégration. Ne pas en ajouter sans accord.
- **Câblage des services** : `config/services.yaml` (ou `.php`) indique si l'autowiring est actif et quelles interfaces sont liées à quelles implémentations.

**Erreurs fréquentes.**

- Écrire `#[Route]` avec le namespace `Annotation` dans un projet Symfony 8, ou des attributs PHP 8 dans un projet en PHP 7.
- Utiliser `self::$container` dans un projet récent, ou `static::getContainer()` avant Symfony 5.3.
- Créer `tests/Unit/...` alors que le projet range tout dans `tests/Service/...`.
- Supposer que `src/Service` existe, ou qu'une classe dans `src/Entity` est forcément une entité Doctrine.

---

## 2. Architecture Symfony

### 2.1 Services et responsabilités

**Explication.** Un service est un objet sans état propre à une requête, qui rend un service précis : calculer un prix, envoyer une notification, appeler une API. Symfony crée les services et leur fournit leurs dépendances. Une classe avec une responsabilité claire et peu de dépendances est facile à tester unitairement.

**Exemple.**

```php
namespace App\Billing;

final class InvoiceNumberGenerator
{
    public function __construct(private InvoiceRepository $invoices) {}

    /** Format AAAA-NNNNN, numérotation reprise à 1 chaque année. */
    public function next(\DateTimeImmutable $date): string
    {
        $count = $this->invoices->countForYear((int) $date->format('Y'));

        return sprintf('%s-%05d', $date->format('Y'), $count + 1);
    }
}
```

**Conséquence sur les tests.** On teste la règle (le format, la remise à zéro annuelle) en fournissant un stub de `InvoiceRepository`. Nul besoin de Symfony.

**Erreurs fréquentes.**

- Considérer qu'un service « à tout faire » avec dix dépendances se teste comme un petit service. Le nombre de doublures nécessaires est un signal à remonter (problème de conception), pas à masquer.
- Stocker un état propre à une requête dans un service partagé : les tests deviennent dépendants de l'ordre d'exécution.

### 2.2 Injection de dépendances par constructeur

**Explication.** Les dépendances d'un service arrivent par son constructeur. C'est ce qui permet de le tester : le test appelle lui-même le constructeur et lui passe des doublures à la place des vrais services.

**Exemple : ce qui est testable et ce qui ne l'est pas.**

```php
// Testable : l'horloge et le client HTTP sont injectés
public function __construct(
    private HttpClientInterface $httpClient,
    private ClockInterface $clock,
) {}

// Difficile à tester : dépendances créées en interne
public function fetchRates(): array
{
    $client = HttpClient::create();          // impossible à remplacer
    $now = new \DateTimeImmutable();         // dépend de l'heure réelle
    // ...
}
```

**Quand.** Toujours vérifier ce point en premier : il décide si un test unitaire est possible.

**Erreurs fréquentes.**

- Contourner une dépendance créée avec `new` (réflexion, sous-classe de test). Signaler plutôt la difficulté et proposer un refactoring, sans modifier le code soi-même.
- Oublier les dépendances injectées par _setter_ (`#[Required]`) ou par propriété : elles existent aussi dans certains projets et doivent être fournies dans le test.

### 2.3 Autowiring et autoconfiguration

**Explication.**

- **Autowiring** : Symfony lit les types des paramètres du constructeur et injecte automatiquement le service correspondant.
- **Autoconfiguration** : Symfony ajoute automatiquement les _tags_ d'une classe selon ce qu'elle implémente ou les attributs qu'elle porte. Par exemple, une classe qui implémente `EventSubscriberInterface` devient un subscriber, une classe marquée `#[AsMessageHandler]` devient un handler Messenger.

```yaml
# config/services.yaml (configuration courante, à vérifier dans le projet)
services:
  _defaults:
    autowire: true
    autoconfigure: true
  App\:
    resource: "../src/"
```

**Conséquence sur les tests.**

- En **test unitaire**, l'autowiring ne joue aucun rôle : le test appelle `new` lui-même. Il n'y a rien à configurer.
- Le câblage (le bon service injecté, le tag présent) ne se vérifie qu'avec le conteneur : test d'intégration, ou commandes `php bin/console lint:container`, `debug:container`, `debug:autowiring`.

**Erreurs fréquentes.**

- Écrire un test unitaire pour « vérifier l'autowiring » : impossible sans conteneur.
- Supposer que l'autowiring est actif partout : vérifier `services.yaml`, certains projets déclarent leurs services explicitement.

### 2.4 Le conteneur de services

**Explication.** Le conteneur construit et fournit tous les services de l'application. Les services sont privés par défaut : on ne peut pas les récupérer avec `$container->get()` en production. Dans les tests, `KernelTestCase` fournit avec `static::getContainer()` un conteneur spécial qui donne accès aussi aux services privés, **à condition qu'ils n'aient pas été supprimés à la compilation** (un service privé que personne n'utilise est retiré).

**Exemple (test d'intégration).**

```php
self::bootKernel();
$generator = static::getContainer()->get(InvoiceNumberGenerator::class);
```

On peut aussi remplacer un service avant de l'utiliser, pour neutraliser une dépendance externe :

```php
self::bootKernel();
static::getContainer()->set(ExchangeRateProvider::class, new FixedExchangeRateProvider(1.10));
```

**Quand.** Seulement en test d'intégration ou fonctionnel, quand on veut le vrai câblage.

**Erreurs fréquentes.**

- Mocker `ContainerInterface` dans un test unitaire pour fournir des services : instancier directement le service testé avec ses dépendances (section 5).
- Échec « service not found » pour un service privé inutilisé : il a été supprimé à la compilation. C'est le comportement normal, pas un bug.
- Remplacer un service avec `set()` après qu'il a déjà été utilisé ou injecté ailleurs : le remplacement n'a pas d'effet sur les services déjà construits.

### 2.5 Interfaces et découplage

**Explication.** Dépendre d'une interface (`MailerInterface`, `HttpClientInterface`, `LoggerInterface`, `EventDispatcherInterface`, `MessageBusInterface`, ou une interface du projet) plutôt que d'une classe concrète permet de remplacer l'implémentation, en production comme en test.

**Conséquence sur les tests.**

- Doubler l'**interface**, pas la classe concrète (`createStub(MailerInterface::class)`, pas `Mailer::class`).
- Si le code dépend d'une classe concrète `final` sans interface, elle n'est pas doublable avec PHPUnit natif. Utiliser l'objet réel s'il n'a pas d'effet externe, sinon le signaler.

**Erreurs fréquentes.**

- Mocker la classe concrète alors qu'une interface existe : le test se lie à l'implémentation.
- Créer une interface « pour pouvoir tester » sans accord : c'est une modification du code métier.

### 2.6 Services tagués et itérables

**Explication.** Un service peut recevoir **tous les services portant un tag** (stratégies, handlers, normaliseurs, fournisseurs) sous forme d'itérable :

```yaml
services:
  App\Pricing\PriceCalculator:
    arguments: [!tagged_iterator app.price_rule]
```

Ou avec l'attribut `#[AutowireIterator('app.price_rule')]`, disponible depuis Symfony 6.4. L'ancien attribut `#[TaggedIterator]` reste utilisable dans les versions qui le supportent, mais il est déprécié depuis Symfony 7.1 au profit de `#[AutowireIterator]`. Pour les projets plus anciens, vérifier la disponibilité de l'attribut dans la version installée. La syntaxe YAML `!tagged_iterator` reste une autre possibilité.

**Ce que le conteneur injecte réellement.** Pas un tableau, mais un `Symfony\Component\DependencyInjection\Argument\RewindableGenerator` (classe `@internal`). Vérifié dans `vendor/symfony/dependency-injection/Argument/RewindableGenerator.php` en 8.2.2 et lu en 5.4.3 : il implémente `IteratorAggregate` et `Countable`, et chaque `getIterator()` rappelle la fonction génératrice, donc **chaque `foreach` repart du début** et `count()` fonctionne.

| Ce que le test passe                             | `foreach` répété                                                                         | `count()`             | Accès par index `$rules[0]` | `array_map()` et autres `array_*` |
| ------------------------------------------------ | ---------------------------------------------------------------------------------------- | --------------------- | --------------------------- | --------------------------------- |
| Tableau `[$a, $b]`                               | Oui                                                                                      | Oui                   | **Oui**                     | **Oui**                           |
| `new \ArrayIterator([...])`                      | Oui                                                                                      | Oui                   | **Oui** (`ArrayAccess`)     | Non (`TypeError`)                 |
| Générateur PHP (`(function () { yield $a; })()`) | **Non** : `Exception` « Cannot traverse an already closed generator » au second parcours | **Non** (`TypeError`) | Non                         | Non                               |
| `RewindableGenerator` réel (production)          | Oui                                                                                      | Oui                   | Non                         | Non                               |

Comportements des trois premières lignes vérifiés en PHP 8.6.1.

**Impact sur les tests.**

- Un test qui passe un **tableau** peut masquer un bug de production : le code qui fait `array_map()` ou `$rules[0]` sur l'itérable fonctionne en test et lève une `TypeError` avec le conteneur.
- Un test qui passe un **générateur PHP** peut produire un faux échec (second parcours, `count()`) alors que la production fonctionne, ou cacher qu'un seul parcours est fait.
- Choisir la valeur de test d'après ce que le code fait de l'itérable : `new \ArrayIterator([...])` est itérable plusieurs fois, dénombrable, et refusé par les fonctions `array_*` comme en production ; mais il accepte l'accès par index, contrairement au `RewindableGenerator`. Si le code accède par index, ou si la fidélité compte, un petit `IteratorAggregate` + `Countable` écrit dans le dossier de tests, ou un test d'intégration avec le vrai conteneur, est plus sûr. Si le code parcourt l'itérable plusieurs fois, ajouter un test qui le prouve.
- L'**ordre** des services (attribut `priority` du tag, `default_priority_method`) et leur **présence** ne se vérifient qu'avec le conteneur : test d'intégration (`static::getContainer()->get(PriceCalculator::class)`) ou `debug:container --tag=app.price_rule`.
- `RewindableGenerator` est interne à Symfony : ne pas l'instancier dans un test unitaire pour « imiter la production » ; l'utiliser seulement à travers le conteneur.

**Erreurs fréquentes.**

- Typer l'itérable `array` dans le code et le tester avec un tableau : le conteneur refuse alors l'injection, ce que seul un test d'intégration ou `lint:container` révèle.
- Supposer l'ordre des services tagués sans lire les priorités.

---

## 3. Composants courants et leurs conséquences sur les tests

| Composant            | Rôle                                                            | Test unitaire de la classe qui l'utilise                                    | Quand passer à l'intégration ou au fonctionnel                       |
| -------------------- | --------------------------------------------------------------- | --------------------------------------------------------------------------- | -------------------------------------------------------------------- |
| Contrôleur + routing | Transformer une requête HTTP en réponse                         | Rarement utile (voir section 6)                                             | Presque toujours : `WebTestCase`                                     |
| Service métier       | Porter les règles                                               | **Cas idéal** : `TestCase` + doublures                                      | Si le service n'est qu'une orchestration de composants réels         |
| Repository Doctrine  | Lire et écrire en base                                          | Stub du repository dans le service qui l'utilise                            | Pour tester les requêtes elles-mêmes : `KernelTestCase` + vraie base |
| EventDispatcher      | Découpler par événements                                        | Mock de `EventDispatcherInterface`, ou listener appelé directement          | Pour vérifier que le listener est bien enregistré                    |
| Messenger            | Traiter des messages, souvent en asynchrone                     | Mock de `MessageBusInterface` ; handler appelé directement                  | Transport `in-memory://` pour vérifier l'envoi réel                  |
| HttpClient           | Appeler des API externes                                        | `MockHttpClient` + `MockResponse` (sans noyau)                              | Rarement nécessaire                                                  |
| Mailer               | Envoyer des e-mails                                             | Mock de `MailerInterface`                                                   | Assertions mailer de `KernelTestCase`/`WebTestCase`                  |
| Logger               | Journaliser                                                     | `NullLogger` ; mock seulement si le log est une exigence                    | Rarement nécessaire                                                  |
| Request / Response   | Lire une requête, produire une réponse (listeners, subscribers) | Objets réels (`Request::create()`), assertions sur la réponse (section 3.9) | Routing et contrôleurs : `WebTestCase`                               |

### 3.1 Contrôleurs et routing

**Rôle.** Le routing associe une URL et une méthode HTTP à un contrôleur. Le contrôleur lit la requête, appelle des services, et renvoie une `Response`. Les attributs (`#[Route]`, `#[IsGranted]`, `#[MapRequestPayload]`…) ajoutent du comportement que **seul le noyau exécute**.

**Conséquence.** Un contrôleur se teste par des requêtes HTTP simulées (section 6). La logique métier qu'il contient devrait idéalement être dans un service testé unitairement.

### 3.2 Services métier

**Rôle.** Ils portent les règles de l'application. **Conséquence.** C'est là que l'essentiel des tests unitaires doit se concentrer (section 5).

### 3.3 Repositories et Doctrine

**Rôle.** Un repository encapsule les requêtes ; l'`EntityManager` suit les entités et écrit en base au `flush()`. **Conséquence.** Un stub de repository permet de tester le service qui l'utilise, mais ne teste jamais la requête. Voir section 7.

### 3.4 EventDispatcher

**Rôle.** Un service annonce qu'un événement s'est produit ; des listeners ou subscribers réagissent, sans que le service les connaisse.

**Exemple : vérifier qu'un service publie un événement.**

```php
$dispatcher = $this->createMock(EventDispatcherInterface::class);
$dispatcher->expects($this->once())
    ->method('dispatch')
    ->with($this->isInstanceOf(OrderPlacedEvent::class))
    ->willReturnArgument(0);   // dispatch() renvoie l'objet événement

$service = new OrderService($this->createStub(OrderRepository::class), $dispatcher);
$service->place($order);
```

**Exemple : tester un subscriber.** Appeler directement sa méthode avec un vrai objet événement et vérifier l'effet.

```php
$event = new OrderPlacedEvent($order);

(new ReserveStockOnOrderPlaced($stock))->onOrderPlaced($event);
```

**Erreurs fréquentes.**

- Oublier que `dispatch()` renvoie l'événement : sans `willReturnArgument(0)`, la doublure renvoie un objet par défaut au lieu de l'événement, et le code qui lit l'événement retourné se comporte mal.
- Tester `getSubscribedEvents()` en recopiant le tableau qu'elle renvoie : c'est de la configuration. Pour détecter une faute dans le nom de l'événement ou de la méthode sans démarrer le noyau, on peut ajouter le subscriber à un vrai `EventDispatcher` (`addSubscriber()`, puis `dispatch($event, $eventName)`) et vérifier l'effet attendu. Selon la version installée, la priorité déclarée peut se lire avec `getListenerPriority()` (observé en Symfony 8.2) : vérifier dans `vendor/symfony/event-dispatcher/EventDispatcher.php`.
- Vouloir vérifier en test unitaire que le listener est enregistré « pour de vrai » dans l'application : l'enregistrement par le conteneur (autoconfiguration, tags) et l'ordre réel par rapport aux listeners du framework nécessitent le noyau, donc l'intégration (ou `debug:event-dispatcher`).
- Oublier qu'un listener peut arrêter la propagation : les listeners suivants ne s'exécutent plus. Pour un événement du noyau, vérifier dans la version installée si la méthode qui pose le résultat l'arrête elle-même (observé en Symfony 8.2 : `RequestEvent::setResponse()` appelle `stopPropagation()`). Vérifier alors `hasResponse()` et la réponse elle-même.

### 3.5 Messenger

**Rôle.** Un service envoie un message sur un bus ; un handler le traite, immédiatement ou plus tard via un transport (file d'attente).

**Exemple : vérifier l'envoi d'un message (unitaire).**

```php
$bus = $this->createMock(MessageBusInterface::class);
$bus->expects($this->once())
    ->method('dispatch')
    ->with($this->callback(static fn (object $m): bool => $m instanceof SendWelcomeEmail && $m->userId === 42))
    ->willReturnCallback(static fn (object $m): Envelope => new Envelope($m));   // dispatch() renvoie une Envelope

(new RegistrationService($users, $bus))->register($command);
```

**Exemple : tester un handler (unitaire).** Un handler est un service comme un autre : l'instancier et appeler `__invoke()` directement.

```php
$handler = new SendWelcomeEmailHandler($users, $mailer);
$handler(new SendWelcomeEmail(userId: 42));
```

**Intégration.** Pour vérifier qu'un message part réellement sur un transport, configurer ce transport en `in-memory://` dans l'environnement de test, puis lire `InMemoryTransport::getSent()`. Les transports en mémoire sont réinitialisés après chaque test de `KernelTestCase`/`WebTestCase`, et aussi avant chaque nouvelle requête du client de test.

**Erreurs fréquentes.**

- Un stub de bus qui ne renvoie pas d'`Envelope` : le type de retour de `dispatch()` l'impose.
- Tester l'envoi et le traitement dans le même test unitaire : ce sont deux classes, donc deux tests.
- Vérifier les messages envoyés après une seconde requête du client : le transport a été vidé entre-temps.

### 3.6 HttpClient

**Rôle.** Appeler des API externes. **Conséquence.** Symfony fournit `MockHttpClient` et `MockResponse` (`JsonMockResponse` dans les versions récentes), dans le composant `symfony/http-client` lui-même. Ils s'utilisent dans un test unitaire, sans noyau, et sont plus fiables qu'un mock PHPUnit de `HttpClientInterface` dont il faudrait aussi doubler la `ResponseInterface`.

```php
use Symfony\Component\HttpClient\MockHttpClient;
use Symfony\Component\HttpClient\Response\MockResponse;

public function testItReturnsTheRateSentByTheApi(): void
{
    $response = new MockResponse('{"EUR":{"USD":1.08}}', ['http_code' => 200]);
    $client = new MockHttpClient($response);

    $rate = (new ExchangeRateProvider($client))->rate('EUR', 'USD');

    self::assertSame(1.08, $rate);
    self::assertSame('GET', $response->getRequestMethod());
}

public function testItFailsWhenTheApiIsUnavailable(): void
{
    $client = new MockHttpClient(new MockResponse('', ['http_code' => 503]));

    $this->expectException(ExchangeRateUnavailableException::class);   // si le code transforme l'erreur

    (new ExchangeRateProvider($client))->rate('EUR', 'USD');
}
```

**Erreurs fréquentes.**

- Faire de vrais appels réseau dans un test.
- Ne tester que le cas 200 : les codes 4xx/5xx, les délais dépassés et le JSON invalide sont les cas qui cassent en production.
- Supposer quelle exception le code lève sur une erreur HTTP : la lire dans le code (Symfony lève une exception à la lecture du contenu d'une réponse en erreur, sauf si le code désactive ce comportement).

### 3.7 Mailer

**Rôle.** Envoyer des e-mails via `MailerInterface`. **Conséquence.**

- **Unitaire** : mock de `MailerInterface` avec `expects($this->once())` et vérification de l'objet `Email` (destinataire, sujet, contenu). La Skill `phpunit` détaille ce cas (sections Mock et Spy).
- **Intégration / fonctionnel** : `KernelTestCase` et `WebTestCase` fournissent des assertions comme `assertEmailCount()`, `getMailerMessage()`, `assertEmailTextBodyContains()`. Si l'envoi passe par Messenger, utiliser `assertQueuedEmailCount()`.

**Erreurs fréquentes.** Envoyer un vrai e-mail depuis un test : vérifier que `MAILER_DSN` vaut `null://null` dans l'environnement de test.

### 3.8 Logger

**Rôle.** Journaliser via `Psr\Log\LoggerInterface`. **Conséquence.**

- Si le log n'est pas une exigence fonctionnelle, injecter `new NullLogger()` (fourni par `psr/log`) : pas de doublure à configurer.
- Si une règle exige qu'une erreur soit journalisée, utiliser un mock avec `expects($this->once())->method('error')`.

**Erreurs fréquentes.** Vérifier le message exact de chaque log informatif : le test casse dès qu'un texte change, sans que le comportement ait changé.

### 3.9 Requêtes et réponses HTTP en test unitaire

**Rôle.** Un listener du noyau, un subscriber ou un service peut lire une `Request` et produire une `Response` sans contrôleur. `Request` et `Response` sont de vrais objets légers : les construire avec `new` ou `Request::create()`, sans noyau et sans doublure.

**Points à vérifier dans `vendor/` pour la version installée.** Leur comportement varie selon les versions. Les exemples ci-dessous ont été observés en Symfony 8.2 et ne valent pas règle générale.

| Point                                          | Où le lire                                                                                                   | Pourquoi c'est important                                                                                                                             | Observé en Symfony 8.2                                                                                                                                                                                                                    |
| ---------------------------------------------- | ------------------------------------------------------------------------------------------------------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Valeurs serveur et en-têtes ajoutés par défaut | `http-foundation/Request.php`, `create()`                                                                    | Un en-tête par défaut peut fausser un scénario « sans en-tête » : le retirer explicitement (`$request->headers->remove(...)`)                        | `HTTP_HOST=localhost`, port 80, `HTTP_ACCEPT_LANGUAGE='en-us,en;q=0.5'`, pas de `Referer` ; une URI absolue impose l'hôte, le schéma et le port                                                                                           |
| Hôte et schéma comparés par le code            | `Request.php`, `getSchemeAndHttpHost()`, `getHttpHost()`                                                     | Choisir des valeurs de test cohérentes (port, schéma)                                                                                                | Le port est omis s'il est standard (80 en `http`, 443 en `https`)                                                                                                                                                                         |
| Statut par défaut d'une redirection            | `http-foundation/RedirectResponse.php`, constructeur                                                         | Un passage d'une redirection temporaire à permanente (301, 308), que les navigateurs peuvent mettre en cache, doit faire échouer un test             | 302 par défaut ; pour 301 et 308, l'en-tête `Cache-Control` par défaut est retiré                                                                                                                                                         |
| Normalisation et repli des langues             | `Request.php`, `getPreferredLanguage()`, `getLanguages()`                                                    | La locale transmise au code dépend de cette normalisation                                                                                            | `fr-FR` devient `fr_FR` ; essai de la locale complète puis de la langue seule ; `pt` correspond à une locale activée `pt_BR` ; `q=0` ignoré ; repli sur la première locale passée en argument                                             |
| Registre des formats                           | `Request.php`, propriété `$formats`, `setFormat()`, `getMimeType()`, `getMimeTypes()`, `initializeFormats()` | `setFormat()` modifie un registre **statique**, partagé par toutes les instances de `Request` et donc par les tests suivants (paragraphe ci-dessous) | `protected static ?array $formats` (l. 251), initialisé à la demande ; `setFormat()` (l. 1488-1495) l'écrit ; aucune méthode publique ne retire un format ni ne restaure le registre ; `getMimeTypes()` (statique, l. 1381) lit un format |

**Réponses.** Vérifier la classe, le code de statut et les en-têtes qui portent le comportement (`getTargetUrl()` pour une redirection ; `Vary` et `Cache-Control` s'ils sont posés par le code). Voir la Skill `phpunit`, section 3.

**Registre statique des formats.** Un test qui appelle `setFormat()` (directement, ou à travers le code testé) laisse le format enregistré pour toute la suite du processus. Les règles générales de restauration sont dans la Skill `phpunit` (section 10, « État statique et global ») ; ce qui est propre à Symfony :

- Vérifier dans la version installée la déclaration de `$formats` et les méthodes disponibles. Ne pas inventer de méthode `removeFormat()` ou `resetFormats()`.
- Pour un format **qui existait déjà**, sauvegarder `Request::getMimeTypes($format)` puis le réenregistrer avec `setFormat()` après le test.
- Pour un format **ajouté** par le test, l'API publique ne permet pas de le retirer. `setFormat($format, [])` n'est pas une solution : observé en Symfony 8.2, `getMimeType($format)` émet alors l'avertissement « Undefined array key 0 ».
- Restauration exacte possible si `$formats` est `protected` et `Request` non finale : une petite sous-classe dans le dossier de tests lit et réécrit la propriété. Elle dépend d'un détail interne de Symfony : la signaler dans le compte rendu. Elle sert **uniquement** à remettre le registre en place : aucune assertion ne porte sur cet état interne, et la classe testée reste vérifiée par son API publique.

```php
// tests/… : classe de test uniquement, jamais dans src/
final class RequestFormatRegistry extends Request
{
    public static function snapshot(): ?array { return static::$formats; }

    public static function restore(?array $formats): void { static::$formats = $formats; }
}

// dans le test : $saved = RequestFormatRegistry::snapshot() dans setUp(),
// RequestFormatRegistry::restore($saved) dans tearDown()
```

Vérifié en Symfony 8.2.2 par un script hors projet : le format ajouté disparaît, et les formats enregistrés auparavant par un autre code sont conservés, que le registre ait été initialisé ou non avant le test. Si cette restauration n'est pas possible dans la version installée, enregistrer uniquement des formats qui n'interfèrent pas avec les autres tests, et signaler la limite.

**Locales.** Inclure dans les données de test les formes réellement configurées (`framework.enabled_locales` ou équivalent), y compris les locales régionales ou avec script (`pt_BR`, `zh_CN`, `sr_Cyrl`), en plus des formes simples.

**Erreurs fréquentes.**

- Écrire une attente sur le comportement de `Request` de mémoire, sans l'avoir lue dans la version installée.
- Tester l'absence d'un en-tête avec une requête créée par `Request::create()` sans vérifier ses en-têtes par défaut.
- Enregistrer un format avec `setFormat()` sans restaurer le registre, en comptant sur un nom unique pour éviter les collisions.
- Vérifier seulement la classe et l'URL d'une redirection, sans son code de statut.

---

## 4. Stratégies de test

|                 | Unitaire                          | Intégration                                                 | Fonctionnel                                               |
| --------------- | --------------------------------- | ----------------------------------------------------------- | --------------------------------------------------------- |
| Classe de base  | `PHPUnit\Framework\TestCase`      | `Symfony\Bundle\FrameworkBundle\Test\KernelTestCase`        | `Symfony\Bundle\FrameworkBundle\Test\WebTestCase`         |
| Noyau Symfony   | Non                               | Oui (`self::bootKernel()`)                                  | Oui, via le client (`static::createClient()`)             |
| Ce qu'on teste  | Une classe et ses règles          | Plusieurs services réels, le câblage, les requêtes Doctrine | L'application vue de l'extérieur : requête HTTP → réponse |
| Dépendances     | Doublures et objets simples réels | Services réels ; doublures pour l'extérieur (API, e-mail)   | Application complète                                      |
| Base de données | Jamais                            | Souvent (base de test)                                      | Souvent                                                   |
| Vitesse         | Très rapide                       | Plus lent                                                   | Le plus lent                                              |

### 4.1 Test unitaire (`TestCase`)

**Quand.** Toute classe dont le comportement se vérifie à partir de ses entrées et de ses dépendances : services métier, handlers, subscribers, objets valeur, entités avec logique, validateurs, normaliseurs personnalisés.

**Erreur fréquente.** Étendre `KernelTestCase` « par habitude » pour tester un service isolé : le test devient lent, dépend de la configuration et de l'environnement, et n'apporte rien de plus.

### 4.2 Test d'intégration (`KernelTestCase`)

**Exemple.**

```php
use Symfony\Bundle\FrameworkBundle\Test\KernelTestCase;

class InvoiceRepositoryTest extends KernelTestCase
{
    public function testItCountsOnlyInvoicesOfTheRequestedYear(): void
    {
        self::bootKernel();
        $repository = static::getContainer()->get(InvoiceRepository::class);
        // ... préparer des factures en base de test (fixtures du projet)

        self::assertSame(2, $repository->countForYear(2025));
    }
}
```

**Quand.**

- Requêtes Doctrine (DQL, QueryBuilder, SQL natif), mapping des entités.
- Câblage du conteneur : le bon service est injecté, un listener est bien enregistré, une configuration est prise en compte.
- Interaction réelle entre plusieurs services.

**Erreurs fréquentes.**

- Oublier que l'environnement est `test` : la configuration lue est celle de `config/packages/test/` et des blocs `when@test`, avec `.env.test`.
- Partager des données en base entre tests : chaque test doit préparer ses données et repartir d'un état propre (transaction annulée, base réinitialisée, selon l'outillage du projet).

### 4.3 Test fonctionnel (`WebTestCase`)

**Quand.** Le comportement passe par HTTP : routing, contrôleurs, formulaires, sécurité, sérialisation de la réponse, codes HTTP, redirections. Détails en section 6.

**Erreur fréquente.** Tester toutes les règles métier par des tests fonctionnels : lent et peu précis en cas d'échec. Les règles se testent unitairement ; le test fonctionnel vérifie que tout est branché.

### 4.4 Kernel, client et état entre requêtes

**Redémarrage du Kernel entre requêtes.** Par défaut, le `KernelBrowser` redémarre le Kernel avant chaque requête à partir de la deuxième (vérifié dans `vendor/symfony/framework-bundle/KernelBrowser.php`, méthode `doRequest()`, en 5.4.4 et en 8.2.2 ; le détail du redémarrage diffère entre ces versions). Conséquences :

- un service récupéré **avant** une requête (`static::getContainer()->get(...)`) vient de l'ancien conteneur : après la requête, le relire depuis `static::getContainer()` ;
- les entités chargées avant une requête sont gérées par l'**ancien** EntityManager : pour vérifier ce que la requête a écrit, relire depuis l'EntityManager actuel (et `clear()` s'il a déjà servi, Skill `doctrine`, section 2.3) ;
- les services sans état partagé repartent de zéro : un fake ou un spy remplacé par `set()` avant la première requête **disparaît** au redémarrage. Le remplacer à nouveau, ou utiliser la configuration de l'environnement `test`.

`$client->disableReboot()` garde le même Kernel entre les requêtes. Les services réinitialisables (`kernel.reset`) sont alors réinitialisés entre les requêtes principales par le `services_resetter` (lu dans `vendor/symfony/http-kernel/Kernel.php` en 8.2.2) : ne pas compter sur un état conservé dans ces services. À réserver aux cas qui en ont besoin (fake à conserver, transaction englobante), et à signaler dans le test.

**Sessions et authentification.**

- La session du client est conservée entre ses requêtes (cookie). Chaque test crée son client : aucune session ne passe d'un test à l'autre.
- `loginUser()` (Symfony 5.1+) authentifie pour le **pare-feu** indiqué (`main` par défaut) : vérifier le nom du pare-feu dans `security.yaml`.
- Tester les autorisations avec plusieurs clients ou utilisateurs distincts : anonyme, connecté sans le droit, propriétaire, autre utilisateur, administrateur. Un seul utilisateur dans le scénario ne détecte pas un contrôle de propriété supprimé.

**Kernel et état partagé entre tests.**

- `KernelTestCase` arrête le Kernel après chaque test (`tearDown()` appelle `ensureKernelShutdown()`) ; un `tearDown()` redéfini doit appeler `parent::tearDown()`.
- Ne pas démarrer le Kernel dans `setUpBeforeClass()` ni le garder dans une propriété statique : son état fuit d'un test à l'autre.
- `bootKernel()` puis `createClient()` dans le même test est interdit (section 6.2) ; pour un test fonctionnel, créer le client en premier, puis utiliser `static::getContainer()`.
- Le cache (`var/cache/test`), les bases SQLite, les fichiers téléversés et les journaux sont **partagés** par toute la suite et persistent entre les exécutions. Un test qui écrit un fichier lui donne un nom unique et le supprime ; un test qui dépend d'un fichier laissé par une exécution précédente est faux.
- États statiques modifiés pendant une requête (`Request::setFormat()`, `Request::setTrustedProxies()`) : ils survivent au redémarrage du Kernel, car ils sont dans des propriétés statiques du processus (section 3.9 ; Skill `phpunit`, section 10).

**Requêtes successives : précautions.**

- Vérifier la réponse de **chaque** requête avant la suivante ; `followRedirect()` uniquement après avoir vérifié la redirection (code et cible).
- Les transports Messenger en mémoire et les e-mails collectés sont propres à chaque requête (section 3.5) : les vérifier juste après la requête concernée.
- Un parcours utilisateur long (panier → commande → paiement) se découpe en tests indépendants quand c'est possible ; s'il doit rester d'un seul tenant, chaque étape porte ses propres assertions.

**Erreurs fréquentes.**

- Relire en base avec un EntityManager obtenu avant la requête, et conclure que rien n'a été écrit (ou l'inverse).
- Remplacer un service par un fake, faire deux requêtes, et s'étonner que la seconde utilise le vrai service.
- Laisser un test fonctionnel atteindre une vraie API (paiement, e-mail) : vérifier la configuration de l'environnement `test` avant la première exécution, et neutraliser les clients réseau.

---

## 5. Tester les services

**Explication.** Un service Symfony est une classe PHP ordinaire. Pour le tester unitairement, on l'instancie avec `new` et on passe au constructeur des stubs, des mocks, ou des objets réels.

**Exemple.**

```php
use App\Billing\InvoiceNumberGenerator;
use App\Billing\InvoiceRepository;
use PHPUnit\Framework\TestCase;

class InvoiceNumberGeneratorTest extends TestCase
{
    public function testItFormatsTheNumberWithTheYearAndAFiveDigitSequence(): void
    {
        $invoices = $this->createStub(InvoiceRepository::class);
        $invoices->method('countForYear')->willReturn(41);

        $number = (new InvoiceNumberGenerator($invoices))->next(new \DateTimeImmutable('2025-03-10'));

        self::assertSame('2025-00042', $number);
    }

    public function testItStartsAtOneWhenTheYearHasNoInvoice(): void
    {
        $invoices = $this->createStub(InvoiceRepository::class);
        $invoices->method('countForYear')->willReturn(0);

        $number = (new InvoiceNumberGenerator($invoices))->next(new \DateTimeImmutable('2026-01-01'));

        self::assertSame('2026-00001', $number);
    }
}
```

**Que doubler, que garder réel.**

| Dépendance                                        | Choix habituel                                                                                                                      |
| ------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------- |
| Entités, objets valeur, DTO, messages, événements | **Objet réel** (`new Order(...)`, `new Money(1000, 'EUR')`)                                                                         |
| Repository, client HTTP, mailer, bus, dispatcher  | Doublure (stub ou mock selon le besoin, voir Skill `phpunit`)                                                                       |
| Logger sans exigence de log                       | `NullLogger`                                                                                                                        |
| Horloge                                           | Stub de l'interface d'horloge utilisée par le projet (PSR-20 `ClockInterface`, ou `MockClock` si `symfony/clock` est déjà installé) |
| Autre service métier simple, sans effet externe   | Souvent l'objet réel ; doublure s'il est complexe ou testé ailleurs                                                                 |
| `ContainerInterface`                              | **Jamais** dans un test unitaire                                                                                                    |

**Quand.** Pour tout service dont les dépendances sont injectées par le constructeur.

**Erreurs fréquentes.**

- Démarrer le noyau pour récupérer le service testé alors que `new` suffit.
- Mocker le conteneur, ou un service qui reçoit le conteneur pour aller y chercher ses dépendances (_service locator_) : signaler cette conception plutôt que la reproduire dans le test.
- Mocker une entité (`createMock(Order::class)`) au lieu de la construire : le test se lie à des getters et ne vérifie plus un objet réaliste.
- Construire des entités avec des données incohérentes pour « faire passer » le test : les créer dans un état valide selon le code.

---

## 6. Tester les contrôleurs

**Explication.** Le comportement d'un contrôleur dépend de choses que seul le noyau exécute : la route, la méthode HTTP, les attributs (`#[IsGranted]`, `#[MapRequestPayload]`, `#[MapEntity]`), les formulaires, la session, la sécurité, le rendu Twig. Un test fonctionnel avec `WebTestCase` vérifie tout cela en simulant une vraie requête.

### 6.1 Outils de `WebTestCase`

| Outil                                                   | Rôle                                                                         |
| ------------------------------------------------------- | ---------------------------------------------------------------------------- |
| `static::createClient()`                                | Démarre le noyau et crée un navigateur simulé (`KernelBrowser`)              |
| `$client->request('GET', '/url')`                       | Envoie une requête ; renvoie un `Crawler` pour lire le HTML                  |
| `$client->jsonRequest('POST', '/api/...', [...])`       | Envoie une requête avec un corps JSON (versions récentes)                    |
| `$client->submitForm('Envoyer', ['champ' => 'valeur'])` | Remplit et soumet un formulaire de la page                                   |
| `$client->loginUser($user)`                             | Authentifie un utilisateur sans passer par le formulaire de connexion        |
| `$client->followRedirects()` / `followRedirect()`       | Suit les redirections                                                        |
| `$client->getResponse()`                                | La `Response` obtenue                                                        |
| `assertResponseIsSuccessful()`                          | Code HTTP 2xx                                                                |
| `assertResponseStatusCodeSame(403)`                     | Code HTTP exact                                                              |
| `assertResponseRedirects('/login')`                     | Redirection vers une URL                                                     |
| `assertSelectorTextContains('h1', '...')`               | Contenu HTML                                                                 |
| `static::getContainer()`                                | Accès aux services (repository pour vérifier la base, transport en mémoire…) |

Les assertions disponibles varient selon la version : vérifier dans la documentation de la version installée.

**Exemple.**

```php
use Symfony\Bundle\FrameworkBundle\Test\WebTestCase;

class InvoiceControllerTest extends WebTestCase
{
    public function testAnAnonymousVisitorIsRedirectedToTheLoginPage(): void
    {
        $client = static::createClient();

        $client->request('GET', '/invoices');

        self::assertResponseRedirects('/login');
    }

    public function testAnAccountantSeesTheInvoiceList(): void
    {
        $client = static::createClient();
        $accountant = static::getContainer()->get(UserRepository::class)->findOneByEmail('compta@example.com');
        $client->loginUser($accountant);

        $client->request('GET', '/invoices');

        self::assertResponseIsSuccessful();
        self::assertSelectorTextContains('h1', 'Factures');
    }
}
```

L'URL de redirection, le titre et l'utilisateur de test dépendent du projet : les lire dans la configuration de sécurité, les templates et les fixtures, ne pas les inventer.

### 6.2 Quand tester un contrôleur en isolation

Un contrôleur qui étend `AbstractController` utilise le conteneur (`render()`, `redirectToRoute()`, `getUser()`, `createForm()`…). Le tester avec `TestCase` oblige à mocker le conteneur et ces méthodes : le test ne vérifie plus que des appels internes.

Un test unitaire de contrôleur n'a de sens que si le contrôleur est une classe simple, sans `AbstractController`, qui reçoit ses services par le constructeur et contient une vraie logique. Dans la plupart des cas, il vaut mieux tester unitairement le service appelé et vérifier le contrôleur en fonctionnel.

**Erreurs fréquentes.**

- Appeler `self::bootKernel()` puis `static::createClient()` dans le même test : Symfony l'interdit.
- Utiliser la base de développement : vérifier que l'environnement de test pointe vers une base dédiée (souvent un suffixe `_test` configuré par la recette Doctrine).
- Ne tester que l'utilisateur autorisé : les cas « non connecté » et « connecté sans le bon rôle » sont ceux qui protègent l'application.
- Vérifier le HTML complet de la page : cibler l'élément qui prouve le comportement.

---

## 7. Tester Doctrine

### 7.1 Deux tests différents

|                    | Test unitaire d'un service qui utilise un repository               | Test d'intégration du repository                              |
| ------------------ | ------------------------------------------------------------------ | ------------------------------------------------------------- |
| Ce qui est vérifié | La logique du **service** à partir de ce que le repository renvoie | La **requête** : filtres, jointures, tri, pagination, mapping |
| Repository         | Stub (ou fake en mémoire)                                          | Vrai repository, vraie base de test                           |
| Classe de base     | `TestCase`                                                         | `KernelTestCase`                                              |

### 7.2 Ce qu'un mock de repository ne prouve pas

**Explication.** Quand on écrit `$repository->method('findOverdue')->willReturn([$invoice])`, on **décide** de ce que la méthode renvoie. Le test ne dit rien sur la requête réelle : elle peut être fausse, mal filtrée, ou ne pas fonctionner avec le schéma réel, le test passera quand même.

**Exemple : unitaire du service (correct pour ce qu'il teste).**

```php
public function testItSendsAReminderForEachOverdueInvoice(): void
{
    $invoices = $this->createStub(InvoiceRepository::class);
    $invoices->method('findOverdue')->willReturn([new Invoice(/* ... */), new Invoice(/* ... */)]);

    $mailer = $this->createMock(MailerInterface::class);
    $mailer->expects($this->exactly(2))->method('send');

    (new OverdueReminder($invoices, $mailer))->sendReminders();
}
```

Ce test prouve : « pour chaque facture que le repository renvoie, un rappel part ». Il ne prouve pas que `findOverdue()` renvoie les bonnes factures. Cela demande un test d'intégration avec des factures en base (échues, non échues, déjà payées) et une vérification du résultat.

### 7.3 Limites des mocks Doctrine

**Erreurs fréquentes.**

- Mocker `EntityManagerInterface`, `QueryBuilder`, `Query` pour tester une méthode de repository : on recopie la construction de la requête dans le test, qui casse au moindre refactoring sans rien prouver sur le SQL.
- Vérifier `persist()` puis `flush()` avec des mocks et conclure que l'entité « est enregistrée ». Le test prouve seulement que les méthodes ont été appelées. Si la sauvegarde fait partie du contrat, ce mock est acceptable ; s'il faut prouver ce qui est réellement écrit (contraintes, cascades, valeurs par défaut), c'est un test d'intégration.
- Mocker une classe de repository concrète qui étend `ServiceEntityRepository` alors qu'une interface du projet existe : doubler l'interface.
- Utiliser SQLite en test alors que la production tourne sur PostgreSQL ou MySQL, et conclure que les requêtes sont validées : les différences de dialecte peuvent masquer des erreurs. Suivre la configuration du projet et signaler l'écart.

**Alternative au mock pour les tests unitaires.** Un _fake_ (repository en mémoire qui implémente l'interface du projet) rend les tests de service plus lisibles quand le repository est appelé plusieurs fois. Voir la Skill `phpunit`, section Mock/Stub/Spy/Fake.

---

## 8. Bonnes pratiques et erreurs fréquentes

| À faire                                                                                                         | À éviter                                                                                       | Pourquoi                                                                |
| --------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------- |
| Doubler seulement les frontières (base, HTTP, e-mail, bus, horloge)                                             | Doubler chaque dépendance, y compris entités et objets valeur                                  | Trop de mocks : le test décrit l'implémentation au lieu du comportement |
| Tester le code du projet                                                                                        | Tester que Symfony fait son travail (le routeur route, l'autowiring injecte, Doctrine hydrate) | Le framework a ses propres tests                                        |
| Reprendre les conventions du projet (dossiers, classes de base, fixtures, nommage)                              | Imposer une structure « standard »                                                             | Cohérence et maintenance                                                |
| Déduire le comportement attendu du code, de sa documentation ou de l'utilisateur                                | Inventer une règle (« un montant négatif devrait être refusé »)                                | Un test faux est pire qu'un test absent                                 |
| Repérer ce qui relève de l'intégration et le dire                                                               | Déguiser un test d'intégration en test unitaire à coups de mocks                               | Le test passe mais ne prouve rien                                       |
| Configurer les services externes pour l'environnement de test (`null://null`, `in-memory://`, `MockHttpClient`) | Laisser un test envoyer un vrai e-mail ou appeler une vraie API                                | Effets de bord et tests instables                                       |

### Signes qu'un test unitaire devrait être un test d'intégration

- Il faut mocker `EntityManagerInterface`, `QueryBuilder` ou `Connection` pour qu'il tourne.
- Il faut mocker le conteneur, la `RequestStack`, la session ou le `Security`/`TokenStorage` en cascade.
- Ce qui compte est une requête SQL, un mapping, une configuration ou un attribut Symfony (`#[Route]`, `#[IsGranted]`, `#[AsEventListener]`).
- Le test contient plus de lignes de configuration de mocks que d'assertions.

Dans ces cas : proposer un test d'intégration ou fonctionnel, ou signaler un problème de conception, au lieu d'empiler les doublures.

---

## 9. Checklist de décision

Pour chaque classe à tester, répondre dans l'ordre :

1. **Versions et conventions vérifiées ?** `composer.lock`, configuration PHPUnit, tests existants. Sinon, commencer par là (section 1).
2. **La classe contient-elle une logique propre** (calcul, décision, transformation, orchestration avec des règles) ?
   - Non (simple délégation, configuration, getters/setters) → pas de test unitaire dédié ; elle sera couverte par un test de plus haut niveau.
3. **Le comportement à vérifier passe-t-il par HTTP** (route, sécurité, formulaire, code de réponse) ?
   - Oui → **test fonctionnel** (`WebTestCase`).
4. **Le comportement à vérifier est-il une requête en base, un mapping, ou le câblage du conteneur ?**
   - Oui → **test d'intégration** (`KernelTestCase`).
5. **Les dépendances sont-elles injectées et doublables** (constructeur, interfaces) ?
   - Oui → **test unitaire** (`TestCase`) : `new` + doublures aux frontières + objets réels pour entités et objets valeur.
   - Non (`new` interne, appels statiques, conteneur injecté) → signaler le problème de testabilité ; proposer un refactoring ou un test d'intégration, sans modifier le code.
6. **Une règle attendue est-elle floue ou absente du code ?** → poser la question avant d'écrire le test.

| Type de classe                                                                                | Test par défaut                                                                                | Complément éventuel                                                                                                                 |
| --------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------- |
| Service métier                                                                                | Unitaire                                                                                       | —                                                                                                                                   |
| Handler Messenger                                                                             | Unitaire (appel direct de `__invoke()`)                                                        | Intégration pour le routage du message                                                                                              |
| Event subscriber / listener                                                                   | Unitaire (appel direct de la méthode)                                                          | Intégration pour l'enregistrement                                                                                                   |
| Client d'API (HttpClient)                                                                     | Unitaire avec `MockHttpClient`                                                                 | —                                                                                                                                   |
| Entité / objet valeur avec logique                                                            | Unitaire, objets réels                                                                         | —                                                                                                                                   |
| Repository Doctrine                                                                           | Intégration (base de test)                                                                     | —                                                                                                                                   |
| Contrôleur                                                                                    | Fonctionnel                                                                                    | Unitaire du service qu'il appelle                                                                                                   |
| Commande console                                                                              | Intégration avec `CommandTester` si elle dépend du conteneur ; sinon, tester le service appelé | —                                                                                                                                   |
| Validateur, normaliseur, voter personnalisé                                                   | Unitaire                                                                                       | Intégration si leur enregistrement compte                                                                                           |
| Formulaire (`FormType`)                                                                       | Unitaire avec `TypeTestCase` si le type n'a pas besoin de Doctrine ni de services              | Intégration avec le vrai composant Form et le validateur (contraintes, `EntityType`) ; fonctionnel pour la soumission par une route |
| Contrôle d'accès (`access_control`, `#[IsGranted]`, contrôle de propriété dans le contrôleur) | Fonctionnel : anonyme, sans le droit, autre utilisateur, propriétaire                          | Unitaire du voter qui porte la règle                                                                                                |
| Listener ou subscriber Doctrine                                                               | Unitaire (logique, `UnitOfWork` doublé si nécessaire)                                          | Intégration pour l'effet réel après `flush()` (Skill `doctrine`, section 7.3)                                                       |
| Itérable de services tagués                                                                   | Unitaire avec un itérable fidèle (section 2.6)                                                 | Intégration pour la présence et l'ordre des services                                                                                |
