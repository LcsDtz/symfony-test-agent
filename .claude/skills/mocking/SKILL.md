---
name: mocking
description: Stratégie de mocking et d'isolation des dépendances pour les tests PHP (Symfony, Doctrine, PHPUnit), surtout unitaires. À utiliser pour décider s'il faut doubler une dépendance, choisir entre mock, stub, spy, fake et dummy, choisir entre vérifier un état ou une interaction, isoler un service qui a plusieurs dépendances (repository, EntityManager, client HTTP ou API, mailer, bus de messages, horloge, système de fichiers, logger), traiter les classes finales, concrètes ou statiques difficiles à doubler, traiter un SDK externe instancié dans le code (Stripe, Mailjet, appels statiques) et proposer un adaptateur injecté, tester entités, DTO et objets valeur sans doublure, ou relire un test sur-mocké ou trop couplé à l'implémentation. Ne couvre pas la syntaxe PHPUnit des doublures, qui est dans la Skill phpunit.
---

# Mocking : choisir la bonne doublure, ou ne pas en utiliser

Cette Skill aide à **décider** : faut-il remplacer cette dépendance ? Par quoi ? Que faut-il vérifier ? Un autre type de test serait-il plus juste ?

**Liens avec les autres Skills.**
- Syntaxe PHPUnit (`createStub()`, `createMock()`, `expects()`, `with()`, `willReturn*()`, différences entre versions) : Skill `phpunit`. Rappel des deux règles de version les plus importantes : `with()` uniquement sur un mock créé par `createMock()`, et `expects($this->any())` à éviter (déprécié en PHPUnit 13).
- Types de tests Symfony, `MockHttpClient`, transport `in-memory://` : Skill `symfony`.
- Repositories, EntityManager, requêtes, base de test : Skill `doctrine`.

Pour chaque notion : **définition**, **quand l'utiliser**, **quand l'éviter**, **exemple**, **pièges**.

---

## 1. Le principe directeur

**Un test doit échouer quand le comportement change, et seulement dans ce cas.**

Chaque doublure est une hypothèse écrite dans le test : « cette dépendance se comporte ainsi ». Plus il y a de doublures, plus le test décrit l'implémentation, et moins il protège le comportement. Le but n'est donc pas de tout isoler, mais d'isoler **ce qui rend le test lent, non déterministe ou dépendant de l'extérieur** :

- base de données, réseau, système de fichiers, file de messages ;
- heure système, aléatoire ;
- envoi d'e-mails, de SMS, de paiements ;
- services lourds ou testés séparément.

Tout le reste (entités, objets valeur, DTO, petits services purs) reste **réel** par défaut.

---

## 2. Les cinq doublures

| Doublure | Définition | Vérifie | Construite avec |
|---|---|---|---|
| **Dummy** | Objet passé pour satisfaire une signature, jamais utilisé dans le scénario | Rien | `createStub()` sans configuration, ou `NullLogger`, ou un objet réel trivial |
| **Stub** | Fournit des réponses préprogrammées (entrées indirectes) | Rien : le test vérifie le **résultat** | `createStub()` + `willReturn*()` / `willThrowException()` |
| **Mock** | Porte des attentes sur la façon dont il est appelé (sorties indirectes) | L'**interaction**, déclarée avant l'action | `createMock()` + `expects()` |
| **Spy** | Enregistre les appels pour des assertions **après** l'action | L'interaction, vérifiée a posteriori | Classe écrite à la main, ou capture via `willReturnCallback()` |
| **Fake** | Implémentation simplifiée mais fonctionnelle | Rien en soi : on vérifie l'**état** obtenu | Classe écrite à la main (repository en mémoire, horloge figée…) |

Vocabulaire issu de Gerard Meszaros (*xUnit Test Patterns*) et popularisé par Martin Fowler (*Mocks Aren't Stubs*). Voir les références en fin de fichier.

### 2.1 Dummy

- **Utiliser** : un paramètre obligatoire n'a aucun rôle dans le scénario testé.
- **Éviter** : si le scénario finit par l'utiliser, ce n'est plus un dummy ; configurer un stub.
- **Exemple** : `new RenewalService($repo, $gateway, $notifier, $bus, $clock, new NullLogger())` — le logger n'intéresse pas le test.
- **Piège** : un dummy `createStub()` renvoie des valeurs par défaut (`null`, `0`, `''`, stubs imbriqués). Si le code l'utilise sans qu'on le sache, le test passe « par hasard ».
- **Précision technique** : PHPUnit n'a pas de type « dummy ». Un `createStub()` non configuré peut **jouer le rôle** de dummy tant qu'il n'est jamais utilisé, mais reste **techniquement un stub** : il accepte n'importe quel appel sans erreur et renvoie une valeur par défaut. Le risque est donc qu'un **appel inattendu passe inaperçu** : si le code se met à utiliser cette dépendance (par exemple notifier alors qu'il ne devrait pas), le test reste vert. Si l'absence d'appel fait partie du contrat, ce n'est plus un dummy : utiliser un mock avec `expects($this->never())` sur la méthode concernée, et seulement sur celle-là.

### 2.2 Stub

- **Utiliser** : la dépendance *fournit* une donnée ou une erreur (repository en lecture, configuration, horloge, passerelle qui répond).
- **Éviter** : quand l'effet à prouver est un appel sortant (envoi, publication) : il faut un mock ou un spy.
- **Piège** : réimplémenter la logique testée dans un `willReturnCallback()`. Un stub renvoie des valeurs **choisies pour le scénario**, pas calculées.
- **Piège** : un stub ne vérifie pas les arguments qu'il reçoit. Si ces arguments conditionnent le scénario (identifiant, format, options, contexte transmis), appeler la bonne méthode avec de mauvais arguments est un bug que le test doit détecter : mock ou capture (section 10.2).

### 2.3 Mock

- **Utiliser** : le comportement à prouver **est** un appel vers l'extérieur, sans valeur de retour exploitable : notifier, publier un message, enregistrer, débiter.
- **Éviter** : pour fournir des données (stub), pour vérifier des appels internes sans valeur métier (getter appelé deux fois), pour des dépendances dont seul le résultat compte.
- **Piège** : chaque `expects()` est une contrainte sur l'implémentation. Ne mettre d'attente que sur ce qui fait partie du **contrat** de la classe.
- **Piège inverse** : un argument non contraint dans `with()` n'est pas vérifié (Skill `phpunit`, section 6). Pour chaque paramètre de la méthode doublée, y compris ceux que le code laisse à leur valeur par défaut, décider : le contraindre s'il fait partie du contrat (nom de route, identifiant, montant, type d'URL), sinon le laisser libre **et le signaler** dans le compte rendu. Préférer `identicalTo()` à une valeur littérale (comparée avec `==`) quand le type ou l'instance comptent.

### 2.4 Spy

- **Utiliser** : il faut inspecter en détail ce qui a été envoyé (contenu d'un message, ordre de plusieurs publications), avec des messages d'échec lisibles.
- **Éviter** : quand un simple `expects($this->once())` suffit.
- **Piège** : un spy qui enregistre tout incite à tout vérifier. N'asserter que ce qui compte.

### 2.5 Fake

- **Utiliser** : la dépendance est un **stockage** ou un service à état sollicité plusieurs fois (repository, cache, horloge, bus) ; on veut vérifier l'état final plutôt que la séquence d'appels.
- **Éviter** : si le fake devient aussi complexe que l'original, ou s'il faut prouver le comportement réel (requête SQL, API réelle) : test d'intégration.
- **Piège** : un fake peut diverger de l'implémentation réelle. Le garder trivial, et idéalement le valider par un **test de contrat** (section 9.2).

---

## 3. État ou interaction ?

| | Test basé sur l'état | Test basé sur les interactions |
|---|---|---|
| Question posée | « Quel est le résultat ? » | « Qui a été appelé, avec quoi ? » |
| Vérifie | Valeur retournée, état d'un objet, contenu d'un fake | Appels sur des mocks ou spies |
| Doublures typiques | Stubs, fakes | Mocks, spies |
| Robustesse au refactoring | **Élevée** | Plus faible : lié à la façon de faire |
| À privilégier | **Par défaut** | Quand l'appel sortant est le comportement lui-même |

**Règle pratique.**
1. Si la méthode **retourne** quelque chose ou **modifie un objet observable** → vérifier l'état.
2. Si l'effet est **uniquement** un appel vers l'extérieur (e-mail, message, paiement, log exigé) → vérifier l'interaction, et seulement celle-là.
3. Ne pas vérifier les deux pour la même chose : si l'état prouve le comportement, l'interaction est redondante. Exception : garder les deux quand chacune détecte une régression différente. Par exemple, pour « aucune redirection », `expects($this->never())` sur le générateur d'URL détecte un appel superflu, et `hasResponse() === false` détecte une réponse construite sans le générateur.

---

## 4. Isolation, injection et interfaces

### 4.1 Ce qui rend une classe isolable

| Le code… | Isolable ? | Que faire |
|---|---|---|
| Reçoit ses dépendances par le constructeur | Oui | Passer des doublures |
| Dépend d'**interfaces** | Oui, facilement | Doubler l'interface |
| Dépend de classes concrètes non finales | Oui, mais fragile | Doubler l'interface si elle existe ; sinon objet réel ou doublure de la classe |
| Dépend d'une classe **`final`** sans interface | Non avec PHPUnit natif | Objet réel si sans effet externe ; sinon signaler |
| Appelle des **méthodes statiques** (`Foo::bar()`) | Non | Signaler ; tester avec l'effet réel ou en intégration |
| Crée ses dépendances avec **`new`** dans une méthode | Non | Signaler ; proposer l'injection (SDK de paiement ou d'e-mail : section 4.3) |
| Lit l'heure (`new \DateTimeImmutable()`, `time()`), l'aléatoire, `$_SERVER`, `getenv()` | Non déterministe | Signaler ; proposer une horloge ou un générateur injecté |
| Reçoit le **conteneur** pour y chercher ses services | Mal | Signaler (service locator) ; ne pas mocker le conteneur |

**Proposer un refactoring n'est pas l'appliquer.** Modifier le code métier pour le rendre testable (extraire une interface, injecter une horloge) exige l'accord de l'utilisateur.

### 4.2 Classes finales, concrètes et statiques : options réalistes

1. **Utiliser l'objet réel** s'il est déterministe et sans effet externe (objet valeur, calculateur, formateur). C'est souvent la meilleure option.
2. **Doubler l'interface** qu'il implémente, si le code dépend de cette interface.
3. **Remonter d'un niveau** : doubler la dépendance que la classe finale utilise elle-même, et garder la classe finale réelle.
4. **Test d'intégration** si la classe encapsule une ressource réelle.
5. **Outils de contournement** (suppression de `final` à la volée, doublage de statiques) : ce sont des dépendances supplémentaires. Ne les utiliser que s'ils sont déjà dans le projet, sinon proposer et demander.

**Piège.** Contourner `final` ou un statique par réflexion produit un test qui dépend de détails internes : à éviter.

### 4.3 Services externes dans un projet legacy : SDK instancié dans le code

**Situation.** Le code crée lui-même le client d'un prestataire, souvent avec des clés écrites en dur ou lues directement dans l'environnement :

```php
// Contrôleur legacy (hypothétique)
public function checkout(Order $order): Response
{
    Stripe::setApiKey('sk_live_…');                                 // état statique global du SDK
    $session = \Stripe\Checkout\Session::create([                   // appel statique : réseau réel
        'line_items' => $this->lineItems($order),
        'mode' => 'payment',
        'success_url' => $this->generateUrl('payment_success', [], UrlGeneratorInterface::ABSOLUTE_URL),
    ]);
    // …
}

// Service legacy (hypothétique)
public function send(string $to, string $subject, string $html): void
{
    $client = new \Mailjet\Client('clé', 'secret', true, ['version' => 'v3.1']);   // new : non remplaçable
    $client->post(Resources::$Email, ['body' => [/* … */]]);
}
```

**Ce qui est impossible proprement.** Aucun test, unitaire ou fonctionnel, ne peut remplacer ce client par une doublure : il n'est pas injecté. Les échappatoires (réflexion, redéfinition de classes du SDK, points d'extension statiques du SDK comme `ApiRequestor::setHttpClient()` ou `Stripe::$apiBase` dans stripe-php 7.116, paramètre `$call` du constructeur `Mailjet\Client` en 1.5.5) modifient un **état global** ou dépendent de détails internes : ne les utiliser qu'avec l'accord de l'utilisateur, en restaurant l'état après chaque test (Skill `phpunit`, section 10), et en signalant leur fragilité.

**Règles.**
- **Ne jamais appeler la véritable API** pour faire passer un test : ni paiement, ni e-mail, ni SMS, même en mode test du prestataire, sans accord explicite. Si le code appelle le service sans possibilité de le remplacer, ce parcours n'est **pas testé**, et c'est signalé.
- Tester tout ce qui ne traverse pas l'appel : branches d'erreur en amont (commande introuvable, utilisateur non propriétaire), construction des données, pages de retour.
- En test fonctionnel, installer un **garde-fou réseau** pour qu'un appel accidentel échoue au lieu de partir (configuration de l'environnement `test`, client HTTP sans accès réseau). Ce garde-fou protège ; il ne remplace pas un test.
- Signaler les clés présentes dans le code comme un problème de sécurité, indépendamment des tests.

**Solution durable : un adaptateur derrière une interface injectée.** À proposer, jamais à appliquer sans accord (le code métier est en lecture seule).

```
Production : PaymentController → PaymentGatewayInterface → StripePaymentGateway → SDK Stripe
Tests      : PaymentController → PaymentGatewayInterface → fake ou mock
```

```php
interface PaymentGatewayInterface
{
    /** @return string URL de paiement du prestataire */
    public function createCheckout(string $orderReference, int $amountInCents, string $currency, string $successUrl, string $cancelUrl): string;
}
```

- `StripePaymentGateway` est le **seul** endroit qui connaît le SDK ; il reçoit sa clé par injection (paramètre ou variable d'environnement via la configuration du conteneur).
- Le contrôleur ou le service se teste unitairement avec un mock de l'interface ; en fonctionnel, l'environnement `test` remplace l'adaptateur par un fake (`when@test` dans `services.yaml`, ou `static::getContainer()->set()` avant la requête, Skill `symfony`, section 4.4).
- L'adaptateur lui-même se teste séparément : avec `MockHttpClient` s'il passe par HttpClient (section 6.4), sinon par un test d'intégration contre le bac à sable du prestataire, **hors suite automatique**, avec l'accord de l'utilisateur.
- Même démarche pour l'envoi d'e-mails : une interface `TransactionalMailerInterface`, ou directement `MailerInterface` de Symfony si le projet utilise Symfony Mailer (`MAILER_DSN=null://null` en test, assertions mailer).

**Paramètres à vérifier sur la doublure.** Ce sont eux qu'un bug change sans que rien d'autre ne casse :
- montant **en centimes et entier** (`identicalTo(1990)`, pas `19.9` ni `'1990'`), devise ;
- référence de la commande et identité du client : celles de la commande traitée, pas d'une autre ;
- URL de succès et d'annulation (route, paramètres, URL absolue) ;
- destinataire, sujet, et données variables d'un e-mail (pas le gabarit complet).

**Risques des doublures trop permissives.** Un stub qui renvoie toujours `'https://checkout.example/ok'` quels que soient les arguments laisse passer un montant faux, une autre commande ou une URL de retour erronée : vérifier ces arguments (section 10.2 ; syntaxe dans la Skill `phpunit`, section 6). Un fake qui accepte tout paiement ne doit pas servir à conclure qu'un paiement « réussi » est correctement traité : un retour sur l'URL de succès ne prouve pas que le paiement a eu lieu. Cette preuve vient du prestataire (webhook signé, vérification de la session) et se teste sur l'adaptateur.

**Mock, stub, fake ou objet réel ?** Les définitions sont en section 2. Pour un prestataire externe : **mock** de l'interface quand l'appel est l'effet attendu (débit, envoi) ; **stub** quand seule la réponse compte (URL de paiement, statut) ; **fake** quand plusieurs tests ou un test fonctionnel ont besoin d'un prestataire qui garde un état (paiements enregistrés) ; **objet réel** jamais dans la suite automatique. Une intégration réelle (bac à sable du prestataire) se justifie seulement pour vérifier l'adaptateur lui-même, ponctuellement et hors suite automatique (section 9.4).

---

## 5. Contexte des exemples

Tous les exemples testent le même petit domaine : le renouvellement mensuel d'abonnements. Les règles sont celles écrites dans ce code, rien de plus.

```php
<?php

namespace App\Billing;

final class Subscription
{
    private string $status = 'active';

    public function __construct(
        private readonly string $id,
        private readonly string $customerEmail,
        private readonly int $monthlyPriceInCents,
        private \DateTimeImmutable $nextRenewalAt,
    ) {}

    /** Un abonnement actif est dû dès que sa date de renouvellement est atteinte. */
    public function isDueAt(\DateTimeImmutable $now): bool
    {
        return $this->status === 'active' && $this->nextRenewalAt <= $now;
    }

    public function renew(): void
    {
        $this->nextRenewalAt = $this->nextRenewalAt->modify('+1 month');
    }

    public function suspend(): void
    {
        $this->status = 'suspended';
    }

    public function id(): string { return $this->id; }
    public function customerEmail(): string { return $this->customerEmail; }
    public function monthlyPriceInCents(): int { return $this->monthlyPriceInCents; }
    public function nextRenewalAt(): \DateTimeImmutable { return $this->nextRenewalAt; }
    public function status(): string { return $this->status; }
}
```

```php
<?php

namespace App\Billing;

interface SubscriptionRepository
{
    /** @return list<Subscription> abonnements dus à la date donnée */
    public function findDueAt(\DateTimeImmutable $now): array;

    public function save(Subscription $subscription): void;
}

interface PaymentGateway
{
    /**
     * @return string identifiant de transaction
     *
     * @throws PaymentDeclined           si le paiement est refusé
     * @throws PaymentGatewayUnavailable si le prestataire ne répond pas correctement
     */
    public function charge(string $customerEmail, int $amountInCents): string;
}

final class PaymentDeclined extends \RuntimeException {}

final class PaymentGatewayUnavailable extends \RuntimeException {}

interface RenewalNotifier
{
    public function paymentFailed(Subscription $subscription): void;
}

final class SubscriptionRenewed
{
    public function __construct(
        public readonly string $subscriptionId,
        public readonly string $transactionId,
    ) {}
}
```

```php
<?php

namespace App\Billing;

use Psr\Clock\ClockInterface;
use Psr\Log\LoggerInterface;
use Symfony\Component\Messenger\MessageBusInterface;

final class RenewalService
{
    public function __construct(
        private SubscriptionRepository $subscriptions,
        private PaymentGateway $payments,
        private RenewalNotifier $notifier,
        private MessageBusInterface $bus,
        private ClockInterface $clock,
        private LoggerInterface $logger,
    ) {}

    /**
     * Débite chaque abonnement dû. Paiement accepté : renouvellement + message publié.
     * Paiement refusé : suspension + notification. Prestataire indisponible : l'exception remonte.
     *
     * @return int nombre d'abonnements renouvelés
     */
    public function renewDueSubscriptions(): int
    {
        $renewed = 0;

        foreach ($this->subscriptions->findDueAt($this->clock->now()) as $subscription) {
            try {
                $transactionId = $this->payments->charge(
                    $subscription->customerEmail(),
                    $subscription->monthlyPriceInCents(),
                );
            } catch (PaymentDeclined) {
                $subscription->suspend();
                $this->subscriptions->save($subscription);
                $this->notifier->paymentFailed($subscription);
                $this->logger->warning('Paiement refusé', ['subscription' => $subscription->id()]);

                continue;
            }

            $subscription->renew();
            $this->subscriptions->save($subscription);
            $this->bus->dispatch(new SubscriptionRenewed($subscription->id(), $transactionId));
            ++$renewed;
        }

        return $renewed;
    }
}
```

Le code utilise `readonly` (PHP 8.1+) et `catch` sans variable (PHP 8.0+). `Psr\Clock\ClockInterface` vient du paquet `psr/clock`. Adapter aux versions du projet.

### 5.1 Fakes réutilisés dans les exemples

Ces classes vivent dans le dossier de tests (par exemple `tests/Double/`), jamais dans `src/`.

```php
<?php

namespace App\Tests\Double;

use App\Billing\Subscription;
use App\Billing\SubscriptionRepository;

final class InMemorySubscriptionRepository implements SubscriptionRepository
{
    /** @var array<string, Subscription> */
    private array $items = [];

    /** @var list<string> identifiants dans l'ordre des sauvegardes */
    public array $savedIds = [];

    public function __construct(Subscription ...$subscriptions)
    {
        foreach ($subscriptions as $subscription) {
            $this->items[$subscription->id()] = $subscription;
        }
    }

    public function findDueAt(\DateTimeImmutable $now): array
    {
        return array_values(array_filter(
            $this->items,
            static fn (Subscription $s): bool => $s->isDueAt($now),
        ));
    }

    public function save(Subscription $subscription): void
    {
        $this->items[$subscription->id()] = $subscription;
        $this->savedIds[] = $subscription->id();
    }
}
```

```php
<?php

namespace App\Tests\Double;

use Psr\Clock\ClockInterface;

final class FrozenClock implements ClockInterface
{
    public function __construct(private \DateTimeImmutable $now) {}

    public function now(): \DateTimeImmutable
    {
        return $this->now;
    }
}
```

```php
<?php

namespace App\Tests\Double;

use Symfony\Component\Messenger\Envelope;
use Symfony\Component\Messenger\MessageBusInterface;

/** Spy : enregistre les messages publiés au lieu de les envoyer. */
final class CollectingMessageBus implements MessageBusInterface
{
    /** @var list<object> */
    public array $dispatched = [];

    public function dispatch(object $message, array $stamps = []): Envelope
    {
        $this->dispatched[] = $message;

        return new Envelope($message, $stamps);
    }
}
```

Si `symfony/clock` est déjà installé (Symfony 6.2+), son `MockClock` peut remplacer `FrozenClock`. Ne pas ajouter la dépendance pour les tests.

---

## 6. Exemples commentés

### 6.1 Service qui dépend d'un repository : stub et vérification d'état

```php
<?php

namespace App\Billing;

use Psr\Clock\ClockInterface;

final class RenewalForecast
{
    public function __construct(
        private SubscriptionRepository $subscriptions,
        private ClockInterface $clock,
    ) {}

    /** Montant attendu au prochain passage de renouvellement, en centimes. */
    public function expectedAmountInCents(): int
    {
        $total = 0;
        foreach ($this->subscriptions->findDueAt($this->clock->now()) as $subscription) {
            $total += $subscription->monthlyPriceInCents();
        }

        return $total;
    }
}
```

```php
<?php

namespace App\Tests\Unit\Billing;

use App\Billing\RenewalForecast;
use App\Billing\Subscription;
use App\Billing\SubscriptionRepository;
use App\Tests\Double\FrozenClock;
use PHPUnit\Framework\TestCase;

class RenewalForecastTest extends TestCase
{
    public function testItSumsThePricesOfTheDueSubscriptions(): void
    {
        $now = new \DateTimeImmutable('2025-03-01 00:00:00');
        $subscriptions = $this->createStub(SubscriptionRepository::class);
        $subscriptions->method('findDueAt')->willReturn([
            new Subscription('sub-1', 'a@example.com', 1990, $now),
            new Subscription('sub-2', 'b@example.com', 4990, $now),
        ]);

        $forecast = new RenewalForecast($subscriptions, new FrozenClock($now));

        self::assertSame(6980, $forecast->expectedAmountInCents());
    }

    public function testItIsZeroWhenNothingIsDue(): void
    {
        $subscriptions = $this->createStub(SubscriptionRepository::class);
        $subscriptions->method('findDueAt')->willReturn([]);

        $forecast = new RenewalForecast($subscriptions, new FrozenClock(new \DateTimeImmutable('2025-03-01')));

        self::assertSame(0, $forecast->expectedAmountInCents());
    }
}
```

**Choix faits.** Repository → **stub** (il fournit des données). Entités → **réelles**. Horloge → **fake**. Vérification → **état** (valeur retournée). Aucun `expects()` : savoir combien de fois `findDueAt()` est appelé ne fait pas partie du contrat.

**Ce que ce test ne prouve pas.** Que `findDueAt()` renvoie vraiment les abonnements dus : c'est la requête du vrai repository, à tester en intégration (Skill `doctrine`).

### 6.2 Service à plusieurs dépendances : choisir une doublure par rôle

| Dépendance de `RenewalService` | Rôle dans le scénario « paiement accepté » | Doublure |
|---|---|---|
| `SubscriptionRepository` | Fournit et enregistre des abonnements | **Fake** (on lira l'état après) |
| `PaymentGateway` | Doit être débitée une fois, du bon montant, pour le bon client ; répond au débit | **Mock** (`once()`, arguments vérifiés, retour `tx-123`) |
| `RenewalNotifier` | Ne doit pas être appelé | **Mock** avec `never()` — ou dummy si un autre test couvre ce point |
| `MessageBusInterface` | Reçoit le message publié | **Spy** (`CollectingMessageBus`) |
| `ClockInterface` | Donne la date | **Fake** (`FrozenClock`) |
| `LoggerInterface` | Sans exigence ici | **Dummy** (`NullLogger`) |

```php
<?php

namespace App\Tests\Unit\Billing;

use App\Billing\PaymentGateway;
use App\Billing\RenewalNotifier;
use App\Billing\RenewalService;
use App\Billing\Subscription;
use App\Billing\SubscriptionRenewed;
use App\Tests\Double\CollectingMessageBus;
use App\Tests\Double\FrozenClock;
use App\Tests\Double\InMemorySubscriptionRepository;
use PHPUnit\Framework\TestCase;
use Psr\Log\NullLogger;

class RenewalServiceTest extends TestCase
{
    private \DateTimeImmutable $now;
    private CollectingMessageBus $bus;

    protected function setUp(): void
    {
        $this->now = new \DateTimeImmutable('2025-03-01 09:00:00');
        $this->bus = new CollectingMessageBus();
    }

    public function testADueSubscriptionIsChargedRenewedAndAnnounced(): void
    {
        $subscription = new Subscription('sub-1', 'alice@example.com', 1990, new \DateTimeImmutable('2025-03-01 00:00:00'));
        $repository = new InMemorySubscriptionRepository($subscription);
        $payments = $this->createMock(PaymentGateway::class);
        $payments->expects($this->once())
            ->method('charge')
            ->with('alice@example.com', 1990)
            ->willReturn('tx-123');

        $renewed = $this->service($repository, $payments)->renewDueSubscriptions();

        self::assertSame(1, $renewed);
        self::assertEquals(new \DateTimeImmutable('2025-04-01 00:00:00'), $subscription->nextRenewalAt());
        self::assertSame(['sub-1'], $repository->savedIds);
        self::assertEquals([new SubscriptionRenewed('sub-1', 'tx-123')], $this->bus->dispatched);
    }

    private function service(
        InMemorySubscriptionRepository $repository,
        PaymentGateway $payments,
        ?RenewalNotifier $notifier = null,
    ): RenewalService {
        return new RenewalService(
            $repository,
            $payments,
            $notifier ?? $this->createStub(RenewalNotifier::class),
            $this->bus,
            new FrozenClock($this->now),
            new NullLogger(),
        );
    }
}
```

**Pourquoi c'est robuste.** Si l'implémentation change (ordre des appels, regroupement des sauvegardes, appel supplémentaire à l'horloge), le test reste vert tant que le résultat est le même. Il échoue si l'abonnement n'est pas renouvelé, pas enregistré, si le message n'est pas publié, ou si le débit n'est pas fait une fois, pour le bon client et le bon montant. Le mock de `PaymentGateway` est justifié : le débit est un effet sortant qui fait partie du contrat, et sa valeur de retour (`tx-123`) est réutilisée dans le message publié.

**Piège.** La méthode d'aide `service()` crée un dummy pour le notifier par défaut : si un scénario doit vérifier la notification, il passe explicitement un mock (exemple suivant).

### 6.3 Vérifier une notification ou une publication : mock justifié

Quand le paiement est refusé, le comportement attendu **est** d'appeler le notifier : un mock est le bon outil.

```php
public function testADeclinedPaymentSuspendsTheSubscriptionAndNotifiesTheCustomer(): void
{
    $subscription = new Subscription('sub-1', 'alice@example.com', 1990, new \DateTimeImmutable('2025-03-01 00:00:00'));
    $repository = new InMemorySubscriptionRepository($subscription);
    $payments = $this->createStub(PaymentGateway::class);
    $payments->method('charge')->willThrowException(new PaymentDeclined('Carte refusée'));

    $notifier = $this->createMock(RenewalNotifier::class);
    $notifier->expects($this->once())
        ->method('paymentFailed')
        ->with($this->identicalTo($subscription));

    $renewed = $this->service($repository, $payments, $notifier)->renewDueSubscriptions();

    self::assertSame(0, $renewed);
    self::assertSame('suspended', $subscription->status());
    self::assertSame([], $this->bus->dispatched);   // aucun message de renouvellement
}
```

(Cette méthode et celles des sections 6.4 « niveau 2 », 6.6 et 6.7 s'ajoutent à `RenewalServiceTest` de la section 6.2, qui fournit `$this->now`, `$this->bus` et `service()`. Ajouter à ses imports les classes utilisées : `PaymentDeclined`, `PaymentGatewayUnavailable`, `SubscriptionRepository`, et pour 6.7 `Psr\Clock\ClockInterface`, `Psr\Log\LoggerInterface`, `Symfony\Component\Messenger\Envelope`, `Symfony\Component\Messenger\MessageBusInterface`.)

**Ce qui est vérifié par interaction** : la notification (effet sortant sans valeur de retour). **Par état** : la suspension et l'absence de message. Le logger n'est pas vérifié : le message de log n'est pas une exigence écrite dans le code. S'il l'était, un mock de `LoggerInterface` avec `expects($this->once())->method('warning')` serait justifié.

### 6.4 Simuler une erreur d'API externe : deux niveaux

**Niveau 1 — l'adaptateur HTTP.** C'est lui qui transforme une réponse HTTP en exception métier. On le teste avec `MockHttpClient` (fourni par `symfony/http-client`), pas avec un mock PHPUnit de `HttpClientInterface`.

```php
<?php

namespace App\Billing;

use Symfony\Contracts\HttpClient\HttpClientInterface;

final class HttpPaymentGateway implements PaymentGateway
{
    public function __construct(private HttpClientInterface $client) {}

    public function charge(string $customerEmail, int $amountInCents): string
    {
        $response = $this->client->request('POST', '/charges', [
            'json' => ['email' => $customerEmail, 'amount' => $amountInCents],
        ]);

        $status = $response->getStatusCode();
        if ($status === 402) {
            throw new PaymentDeclined('Paiement refusé par le prestataire.');
        }
        if ($status >= 500) {
            throw new PaymentGatewayUnavailable(sprintf('Prestataire indisponible (HTTP %d).', $status));
        }

        return $response->toArray()['transaction_id'];
    }
}
```

```php
<?php

namespace App\Tests\Unit\Billing;

use App\Billing\HttpPaymentGateway;
use App\Billing\PaymentDeclined;
use App\Billing\PaymentGatewayUnavailable;
use PHPUnit\Framework\TestCase;
use Symfony\Component\HttpClient\MockHttpClient;
use Symfony\Component\HttpClient\Response\MockResponse;

class HttpPaymentGatewayTest extends TestCase
{
    public function testItReturnsTheTransactionIdAndSendsTheAmount(): void
    {
        $response = new MockResponse('{"transaction_id":"tx-123"}', ['http_code' => 200]);
        $gateway = new HttpPaymentGateway(new MockHttpClient($response, 'https://payments.example.test'));

        $transactionId = $gateway->charge('alice@example.com', 1990);

        self::assertSame('tx-123', $transactionId);
        self::assertSame('POST', $response->getRequestMethod());
        self::assertSame(
            ['email' => 'alice@example.com', 'amount' => 1990],
            json_decode($response->getRequestOptions()['body'], true),
        );
    }

    public function testADeclinedPaymentBecomesAPaymentDeclinedException(): void
    {
        $client = new MockHttpClient(new MockResponse('{}', ['http_code' => 402]), 'https://payments.example.test');

        $this->expectException(PaymentDeclined::class);

        (new HttpPaymentGateway($client))->charge('alice@example.com', 1990);
    }

    public function testAServerErrorBecomesAGatewayUnavailableException(): void
    {
        $client = new MockHttpClient(new MockResponse('', ['http_code' => 503]), 'https://payments.example.test');

        $this->expectException(PaymentGatewayUnavailable::class);
        $this->expectExceptionMessage('HTTP 503');

        (new HttpPaymentGateway($client))->charge('alice@example.com', 1990);
    }
}
```

**Niveau 2 — le service métier.** Il ne connaît que l'interface `PaymentGateway` : un **stub qui lève l'exception** suffit. On vérifie que rien n'a changé.

```php
public function testWhenTheGatewayIsUnavailableTheErrorPropagatesAndNothingIsRenewed(): void
{
    $subscription = new Subscription('sub-1', 'alice@example.com', 1990, new \DateTimeImmutable('2025-03-01 00:00:00'));
    $repository = new InMemorySubscriptionRepository($subscription);
    $payments = $this->createStub(PaymentGateway::class);
    $payments->method('charge')->willThrowException(new PaymentGatewayUnavailable('HTTP 503'));

    try {
        $this->service($repository, $payments)->renewDueSubscriptions();
        self::fail('PaymentGatewayUnavailable aurait dû remonter.');
    } catch (PaymentGatewayUnavailable) {
    }

    self::assertSame('active', $subscription->status());
    self::assertEquals(new \DateTimeImmutable('2025-03-01 00:00:00'), $subscription->nextRenewalAt());
    self::assertSame([], $repository->savedIds);
    self::assertSame([], $this->bus->dispatched);
}
```

**Pièges.**
- Mocker `HttpClientInterface` avec PHPUnit : il faut aussi doubler `ResponseInterface`, et le test recopie l'usage de l'API HTTP. `MockHttpClient` est fait pour cela.
- Doubler `HttpClientInterface` dans le test du **service métier** : il ne dépend pas de HTTP. Doubler l'interface du projet (`PaymentGateway`).
- Ne tester que le code 200 : les erreurs (4xx, 5xx, JSON invalide, délai dépassé) sont les cas qui cassent en production.
- Ici, un code 400 n'est pas traité explicitement : `toArray()` lèvera une exception du client HTTP. C'est un comportement du code à **signaler**, pas une règle à inventer dans un test.

### 6.5 Horloge et dates

La règle `isDueAt()` est dans l'**entité** : elle se teste sans aucune doublure, en passant la date en paramètre. On teste les deux côtés de la limite.

```php
<?php

namespace App\Tests\Unit\Billing;

use App\Billing\Subscription;
use PHPUnit\Framework\TestCase;

class SubscriptionTest extends TestCase
{
    private function subscriptionRenewingAt(string $date): Subscription
    {
        return new Subscription('sub-1', 'alice@example.com', 1990, new \DateTimeImmutable($date));
    }

    public function testItIsDueExactlyAtItsRenewalDate(): void
    {
        self::assertTrue($this->subscriptionRenewingAt('2025-03-01 00:00:00')->isDueAt(new \DateTimeImmutable('2025-03-01 00:00:00')));
    }

    public function testItIsNotDueOneSecondBefore(): void
    {
        self::assertFalse($this->subscriptionRenewingAt('2025-03-01 00:00:00')->isDueAt(new \DateTimeImmutable('2025-02-28 23:59:59')));
    }

    public function testASuspendedSubscriptionIsNeverDue(): void
    {
        $subscription = $this->subscriptionRenewingAt('2025-03-01 00:00:00');
        $subscription->suspend();

        self::assertFalse($subscription->isDueAt(new \DateTimeImmutable('2025-06-01')));
    }

    public function testRenewalMovesTheDateOneMonthLater(): void
    {
        $subscription = $this->subscriptionRenewingAt('2025-03-01 00:00:00');

        $subscription->renew();

        self::assertEquals(new \DateTimeImmutable('2025-04-01 00:00:00'), $subscription->nextRenewalAt());
    }
}
```

Dans le **service**, l'heure vient de l'horloge injectée : `FrozenClock` (fake) la fixe. Le test du service n'a pas à re-tester la limite : il vérifie que la date de l'horloge est bien celle utilisée.

**Pièges.**
- `new \DateTimeImmutable()` dans le code testé : test non déterministe. À signaler, avec une proposition d'horloge injectée.
- `modify('+1 month')` au 31 janvier donne le 3 mars (ou le 2 en année bissextile) : c'est le comportement de PHP. Si le code l'utilise, un test au 31 du mois **documente** ce comportement ; décider s'il est voulu est une question pour l'utilisateur, pas au test.

### 6.6 Le même scénario avec un mock puis avec un fake

**Version mock (interaction).**

```php
public function testItSavesTheRenewedSubscription_withMocks(): void
{
    $subscription = new Subscription('sub-1', 'alice@example.com', 1990, new \DateTimeImmutable('2025-03-01 00:00:00'));

    $repository = $this->createMock(SubscriptionRepository::class);
    $repository->expects($this->once())
        ->method('findDueAt')
        ->with($this->equalTo($this->now))
        ->willReturn([$subscription]);
    $repository->expects($this->once())
        ->method('save')
        ->with($this->identicalTo($subscription));

    $payments = $this->createMock(PaymentGateway::class);
    $payments->expects($this->once())
        ->method('charge')
        ->with('alice@example.com', 1990)
        ->willReturn('tx-123');

    $service = new RenewalService($repository, $payments, $this->createStub(RenewalNotifier::class), $this->bus, new FrozenClock($this->now), new NullLogger());

    $service->renewDueSubscriptions();
}
```

**Version fake (état).**

```php
public function testItSavesTheRenewedSubscription_withAFake(): void
{
    $subscription = new Subscription('sub-1', 'alice@example.com', 1990, new \DateTimeImmutable('2025-03-01 00:00:00'));
    $repository = new InMemorySubscriptionRepository($subscription);
    $payments = $this->createMock(PaymentGateway::class);
    $payments->expects($this->once())
        ->method('charge')
        ->with('alice@example.com', 1990)
        ->willReturn('tx-123');

    $this->service($repository, $payments)->renewDueSubscriptions();

    self::assertSame(['sub-1'], $repository->savedIds);
    self::assertEquals(new \DateTimeImmutable('2025-04-01 00:00:00'), $subscription->nextRenewalAt());
}
```

Dans les deux versions, le paiement est vérifié de la même façon (mock de `PaymentGateway` avec `once()` et les arguments attendus) : le débit est un effet sortant qui fait partie du contrat, et un double débit serait un vrai bug. La comparaison ci-dessous porte donc uniquement sur le **repository** : mock dans la première version, fake dans la seconde.

| | Mock | Fake |
|---|---|---|
| Vérifie | Que `findDueAt()` reçoit la date et que `save()` est appelé | Que l'abonnement est enregistré **dans son nouvel état** |
| Casse si on… | regroupe les sauvegardes, appelle `findDueAt()` deux fois, change la signature interne | ne renouvelle plus, ou n'enregistre plus |
| Lisibilité | Configuration avant l'action, peu d'assertions | Arrange simple, assertions explicites |
| Coût | Aucun code à maintenir | Une petite classe de test à maintenir |
| Risque | Test couplé à l'implémentation | Fake qui diverge du vrai repository |

**Choix.** Le fake gagne dès que le repository est utilisé plusieurs fois ou que l'état final compte. Le mock reste pertinent pour un **appel isolé** dont l'existence est le comportement (notification). Les deux ne prouvent rien sur la requête réelle de `findDueAt()` : test d'intégration.

### 6.7 Un test trop mocké, et sa correction

**Version sur-mockée.**

```php
public function testRenewal_overMocked(): void
{
    $subscription = $this->createMock(Subscription::class);      // impossible ici : la classe est final
    $subscription->expects($this->exactly(2))->method('customerEmail')->willReturn('alice@example.com');
    $subscription->expects($this->once())->method('monthlyPriceInCents')->willReturn(1990);
    $subscription->expects($this->once())->method('renew');
    $subscription->expects($this->atLeastOnce())->method('id')->willReturn('sub-1');

    $clock = $this->createMock(ClockInterface::class);
    $clock->expects($this->once())->method('now')->willReturn($this->now);

    $repository = $this->createMock(SubscriptionRepository::class);
    $repository->expects($this->once())->method('findDueAt')->with($this->now)->willReturn([$subscription]);
    $repository->expects($this->once())->method('save')->with($subscription);

    $payments = $this->createMock(PaymentGateway::class);
    $payments->expects($this->once())->method('charge')->with('alice@example.com', 1990)->willReturn('tx-123');

    $bus = $this->createMock(MessageBusInterface::class);
    $bus->expects($this->once())->method('dispatch')->willReturnCallback(fn (object $m) => new Envelope($m));

    $logger = $this->createMock(LoggerInterface::class);
    $logger->expects($this->never())->method('warning');

    $notifier = $this->createMock(RenewalNotifier::class);
    $notifier->expects($this->never())->method('paymentFailed');

    (new RenewalService($repository, $payments, $notifier, $bus, $clock, $logger))->renewDueSubscriptions();
}
```

**Problèmes.**
1. **Entité mockée** : impossible ici (`final`), et même possible, le test vérifierait des appels de getters au lieu d'un objet réel. `exactly(2)` sur `customerEmail()` casse dès qu'on stocke la valeur dans une variable.
2. **Onze attentes, zéro assertion sur le résultat** : la valeur retournée (`1`) n'est pas vérifiée, ni le contenu du message publié.
3. **Horloge mockée avec `once()`** : appeler `now()` deux fois ne change rien au comportement mais casse le test.
4. **`never()` sur le logger** : décrit un détail sans exigence.
5. **Le test se lit comme une copie du code**, ligne par ligne. Toute réorganisation le casse ; un vrai bug (message publié avec le mauvais identifiant de transaction) passe inaperçu.

**Version corrigée** : celle de la section 6.2. Entité réelle, fakes pour l'horloge, le repository et le bus, stub pour le paiement, dummy pour le logger et le notifier. Elle vérifie **le résultat, l'état et le message publié** — exactement le contrat de la méthode.

---

## 7. Doubler par type de dépendance

| Dépendance | Par défaut | Éviter | Pour la vraie preuve |
|---|---|---|---|
| **Repository** (interface du projet) | Stub pour fournir des données ; fake si plusieurs appels ou état final | Mock avec attentes sur chaque méthode | Intégration avec base de test (Skill `doctrine`) |
| **Repository Doctrine concret** (`ServiceEntityRepository`) | Stub de la classe si pas d'interface | Mocker le `QueryBuilder` qu'il utilise | Intégration |
| **EntityManager** | Ne pas le doubler pour « tester la persistance » ; mock acceptable si l'appel de sauvegarde est le contrat | Mock de `persist()`/`flush()` présenté comme preuve d'écriture | Intégration : écrire, `flush()`, `clear()`, relire |
| **Client HTTP** (`HttpClientInterface`) | `MockHttpClient` + `MockResponse` dans le test de l'adaptateur | Mock PHPUnit de `HttpClientInterface`/`ResponseInterface` | Optionnel : test contre un bac à sable du prestataire, hors suite unitaire |
| **Client d'API métier** (interface du projet) | Stub (réponses, erreurs) dans les services qui l'utilisent | Doubler HTTP dans le test du service | Tests de l'adaptateur avec `MockHttpClient` |
| **SDK de prestataire instancié dans le code** (paiement, e-mail, SMS : `new`, appels statiques) | Non doublable : tester les autres branches, garde-fou réseau en fonctionnel, signaler | Appeler l'API réelle ; contourner par réflexion ou état statique sans accord | Adaptateur derrière une interface injectée (section 4.3), à proposer |
| **Mailer** (`MailerInterface`) | Mock `expects($this->once())` ou spy qui capture l'`Email` | Vérifier chaque en-tête technique | Assertions mailer en test fonctionnel (Skill `symfony`) |
| **Bus de messages** (`MessageBusInterface`) | Spy (`CollectingMessageBus`) ou mock ; renvoyer une `Envelope` | Stub qui ne renvoie pas d'`Envelope` | Transport `in-memory://` en intégration |
| **Horloge** (PSR-20 ou du projet) | Fake (`FrozenClock`, `MockClock` si présent) | Mock avec `once()` sur `now()` | — |
| **Système de fichiers** | Interface du projet doublée (stub/fake) ; ou répertoire temporaire réel en test d'intégration léger | Mocker les fonctions natives PHP (impossible proprement) | Répertoire temporaire créé et supprimé par le test ; adaptateur mémoire si le projet utilise déjà une bibliothèque qui en fournit un |
| **Logger** | `NullLogger` (dummy) | Vérifier les messages informatifs | Mock seulement si un log est une exigence |
| **Générateur aléatoire / d'identifiants** | Stub ou fake déterministe | Laisser l'aléatoire réel dans un test | — |
| **Conteneur de services** | Jamais doublé en test unitaire | — | Intégration |

---

## 8. Entités, DTO et objets valeur

| Type | Doublure ? | Comment tester |
|---|---|---|
| **Objet valeur** (`Money`, `Email`, `DateRange`) | **Jamais** | Instancier ; tester validation, égalité, opérations |
| **DTO** (données sans logique) | **Jamais** | Ne pas tester seul s'il n'a pas de logique ; l'utiliser réel dans les autres tests |
| **Entité** | **Non**, sauf impossibilité | Instancier dans un état valide ; tester ses règles sans Doctrine (Skill `doctrine`, section 3.8) |
| **Événement / message** | **Non** | Instancier ; comparer avec `assertEquals` à l'objet attendu |

**Pourquoi.** Ces objets sont déterministes, sans effet externe et peu coûteux à construire. Les doubler remplace leur comportement réel par une hypothèse, et lie le test à leurs getters.

**Piège.** Une entité difficile à construire (constructeur à quinze paramètres) incite à la mocker. Préférer une méthode d'aide de test ou une fabrique de test ; si le projet utilise déjà une bibliothèque de fabriques, la réutiliser.

---

## 9. Alternatives au mocking

### 9.1 Objet réel

Premier choix pour tout ce qui est déterministe et sans effet externe. Le test est plus court et plus fidèle.

### 9.2 Fake et test de contrat

Un fake (repository en mémoire, horloge figée, bus collecteur) rend les tests orientés état. Pour éviter qu'il diverge de l'implémentation réelle, écrire un **test de contrat** : une classe de test abstraite qui définit les comportements attendus de l'interface, exécutée une fois contre le fake (unitaire) et une fois contre l'implémentation réelle (intégration).

```php
<?php

namespace App\Tests\Contract;

use App\Billing\Subscription;
use App\Billing\SubscriptionRepository;
use PHPUnit\Framework\TestCase;

abstract class SubscriptionRepositoryContractTest extends TestCase
{
    /** Chaque sous-classe fournit son implémentation, déjà remplie avec ces abonnements. */
    abstract protected function repositoryWith(Subscription ...$subscriptions): SubscriptionRepository;

    public function testItReturnsOnlyActiveSubscriptionsWhoseDateIsReached(): void
    {
        $due = new Subscription('due', 'a@example.com', 1000, new \DateTimeImmutable('2025-03-01'));
        $later = new Subscription('later', 'b@example.com', 1000, new \DateTimeImmutable('2025-03-02'));
        $suspended = new Subscription('suspended', 'c@example.com', 1000, new \DateTimeImmutable('2025-02-01'));
        $suspended->suspend();

        $result = $this->repositoryWith($due, $later, $suspended)->findDueAt(new \DateTimeImmutable('2025-03-01'));

        self::assertSame(['due'], array_map(static fn (Subscription $s) => $s->id(), $result));
    }
}
```

La sous-classe « fake » étend `SubscriptionRepositoryContractTest` et renvoie un `InMemorySubscriptionRepository`. La sous-classe « réelle » est un test d'intégration : selon le projet, elle démarre le noyau dans son `setUp()` (ce qui demande de partir de `KernelTestCase` plutôt que de `TestCase` pour la classe abstraite, ou d'utiliser un trait). Adapter à l'infrastructure existante.

### 9.3 Test d'intégration

Quand la vérité est dans la ressource réelle (requête SQL, mapping, configuration Symfony, sérialisation), aucun nombre de doublures ne la remplace. Voir les Skills `symfony` et `doctrine`.

### 9.4 Environnement réel contrôlé

Répertoire temporaire pour les fichiers, base de test, transport en mémoire, mailer `null://null`, bac à sable d'un prestataire. Plus lent, mais prouve le comportement réel. À isoler dans une suite séparée si c'est la convention du projet.

---

## 10. Méthode de décision

### 10.1 Cette dépendance doit-elle être doublée ?

1. Est-ce un **objet valeur, DTO, entité, événement** ? → **Non**, objet réel.
2. A-t-elle un **effet externe** (base, réseau, fichier, e-mail, paiement, file) ? → **Oui**.
3. Est-elle **non déterministe** (heure, aléatoire, identifiants) ? → **Oui** (fake ou stub).
4. Est-elle **lente** ou lourde à construire ? → Oui, probablement.
5. Est-ce un **petit service pur** déjà testé ? → Souvent **non** : l'utiliser réel.
6. Est-elle **`final` / statique / créée avec `new`** ? → Section 4.2 ; signaler si nécessaire.

### 10.2 Vérifier un résultat ou une interaction ?

- La méthode retourne une valeur ou modifie un objet observable → **résultat**.
- Le seul effet est un appel sortant qui fait partie du contrat → **interaction** (mock ou spy).
- Les deux sont possibles → **résultat**, plus l'interaction seulement si elle détecte une régression que le résultat ne voit pas (section 3, règle 3).
- Une dépendance **fournit** une réponse (stub) mais les **arguments** qu'elle reçoit conditionnent le scénario → vérifier ces arguments, même si le résultat est vérifié par ailleurs : un stub qui répond toujours la même chose laisse passer un mauvais argument. Ne contraindre que les arguments significatifs, pas les valeurs techniques sans effet sur le scénario. Syntaxe (`with()`, `callback()`, capture via `willReturnCallback()`) : Skill `phpunit`, sections 6 et 8.

### 10.3 Un fake serait-il plus pertinent ?

Oui si au moins un de ces points est vrai :
- la dépendance est un **stockage** (repository, cache, file) ;
- elle est appelée **plusieurs fois** dans le scénario ;
- plusieurs tests auraient besoin de la **même configuration** de stub ;
- on veut vérifier l'**état final** plutôt que les appels.

Et à condition que le fake reste **trivial** (quelques lignes, sans règle métier propre).

### 10.4 Un test d'intégration serait-il préférable ?

Oui si :
- ce qui compte est une **requête**, un **mapping**, une **configuration**, une **sérialisation** ou un **attribut Symfony** ;
- il faut doubler `EntityManagerInterface`, `QueryBuilder`, `Connection`, le conteneur ou la session pour faire tourner le test ;
- la configuration des doublures est plus longue que le scénario ;
- la classe ne fait qu'**orchestrer** des composants techniques sans règle propre.

### 10.5 Mon test dépend-il trop de l'implémentation ?

Signaux d'alerte :
- `exactly(n)` sur des getters ou des appels internes ;
- `once()` sur une horloge, un logger, un repository en lecture ;
- attentes sur l'**ordre** d'appels qui ne fait pas partie du contrat ;
- doublure de la classe testée, d'une entité ou d'un objet valeur ;
- aucune assertion sur la valeur retournée alors qu'il y en a une ;
- le test ressemble au code ligne par ligne ;
- un refactoring sans changement de comportement le casse.

**Test mental** : réécrire la méthode autrement (autre ordre, variable intermédiaire, boucle différente) en gardant le même résultat. Le test doit rester vert. Puis introduire un vrai bug (mauvais montant, message non publié). Le test doit échouer.

---

## 11. Checklist de relecture d'un test

**Doublures**
- [ ] Chaque doublure remplace une dépendance externe, non déterministe, lente ou testée ailleurs.
- [ ] Aucune entité, objet valeur, DTO ou événement n'est doublé.
- [ ] La classe testée n'est pas doublée.
- [ ] Stub pour fournir, mock ou spy pour vérifier un appel sortant, fake pour un stockage, dummy pour l'inutile.
- [ ] Aucun mock sans `expects()` (sinon : stub) ; aucun `expects($this->any())`.
- [ ] `with()` uniquement sur des mocks (Skill `phpunit`).
- [ ] Les fakes sont dans le dossier de tests, triviaux, et idéalement couverts par un test de contrat.

**Vérifications**
- [ ] Le résultat (valeur retournée, état) est vérifié quand il existe.
- [ ] Les attentes d'interaction se limitent au contrat de la classe.
- [ ] Chaque argument significatif des mocks est contraint, y compris ceux à valeur par défaut, ou l'absence de contrainte est justifiée.
- [ ] Aucun stub ne masque un argument significatif : si ce qu'une dépendance reçoit conditionne le scénario, c'est vérifié (section 10.2).
- [ ] Pas de `exactly()` ni d'ordre imposé sans raison métier.
- [ ] Les cas d'erreur des dépendances (exceptions, réponses invalides) sont couverts.

**Robustesse**
- [ ] Un refactoring sans changement de comportement ne casse pas le test.
- [ ] Un bug réaliste le ferait échouer.
- [ ] Pas d'heure système, d'aléatoire, de réseau, de fichier ou de base réels dans un test unitaire.
- [ ] Aucun test, quel que soit son niveau, n'appelle une véritable API externe (paiement, e-mail, SMS) ; un parcours impossible à isoler est signalé, pas testé contre le vrai service (section 4.3).
- [ ] Le test se lit sans connaître l'implémentation.

**Portée**
- [ ] Ce test unitaire ne prétend pas prouver une requête, un mapping ou une configuration.
- [ ] Si ces points comptent, un test d'intégration existe ou est proposé.
- [ ] Aucune règle métier n'a été inventée : chaque valeur attendue vient du code, de sa documentation ou de l'utilisateur.

---

## 12. Références

- PHPUnit — documentation officielle, chapitre *Test Doubles* : https://docs.phpunit.de/ (choisir la version installée)
- Sebastian Bergmann — *Testing with(out) dependencies* : https://phpunit.expert/articles/testing-with-and-without-dependencies.html
- Sebastian Bergmann — *The Stub/Mock Intervention* : https://phpunit.expert/articles/the-stub-mock-intervention.html
- Martin Fowler — *Mocks Aren't Stubs* : https://martinfowler.com/articles/mocksArentStubs.html
- Gerard Meszaros — *xUnit Test Patterns*, Test Double : http://xunitpatterns.com/Test%20Double.html
- Symfony — Testing : https://symfony.com/doc/current/testing.html
- Symfony — HttpClient, section Testing : https://symfony.com/doc/current/http_client.html
- Symfony — Clock component : https://symfony.com/doc/current/components/clock.html
- PSR-20 Clock : https://www.php-fig.org/psr/psr-20/
