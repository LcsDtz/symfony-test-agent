---
name: phpunit
description: Référence technique pour écrire des tests PHPUnit professionnels en PHP (projets Symfony ou non), unitaires surtout, avec la syntaxe commune aux tests d'intégration et fonctionnels. À utiliser pour écrire, relire ou corriger un test PHPUnit, choisir une assertion, tester une exception (y compris celles des dépendances), écrire un data provider, créer un mock (createMock, expects, method, with) ou un stub (createStub, willReturn), vérifier les arguments transmis aux dépendances, éviter de figer un nombre d'appels, distinguer mock, stub et spy, nommer et isoler des tests (état statique, environnement, heure, session), couvrir les cas nominaux, limites et d'erreur, faire un mutation testing mental, ou repérer un test fragile ou inutile. Couvre PHPUnit 9 à 13 et signale les différences entre versions.
---

# PHPUnit : écrire des tests unitaires fiables

Cette référence explique comment écrire des tests unitaires PHPUnit qui vérifient un comportement réel. Chaque notion suit le même plan : **utilité**, **exemple**, **quand l'utiliser**, **erreurs fréquentes**.

## 0. Avant d'écrire : version de PHPUnit et périmètre

### Vérifier la version

La syntaxe change selon la version. Avant d'écrire quoi que ce soit, lire la version installée dans `composer.lock` (paquet `phpunit/phpunit`) ou lancer `vendor/bin/phpunit --version`.

| Sujet                                              | PHPUnit 9                          | PHPUnit 10                                                   | PHPUnit 11                         | PHPUnit 12                                                    | PHPUnit 13                                                                                                                                                                                                 |
| -------------------------------------------------- | ---------------------------------- | ------------------------------------------------------------ | ---------------------------------- | ------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Métadonnées (`@dataProvider`, `@test`, `@covers`…) | Annotations en docblock            | Attributs PHP (`#[DataProvider]`…) ; annotations encore lues | Attributs ; annotations dépréciées | Attributs uniquement                                          | Attributs uniquement                                                                                                                                                                                       |
| Méthode de data provider                           | Statique recommandée               | **Doit être `static`**                                       | `static`                           | `static`                                                      | `static`                                                                                                                                                                                                   |
| `createStub()`                                     | Disponible (depuis 8.4)            | Disponible                                                   | Disponible                         | Disponible                                                    | Disponible                                                                                                                                                                                                 |
| `withConsecutive()`                                | Disponible                         | **Supprimé**                                                 | Supprimé                           | Supprimé                                                      | Supprimé                                                                                                                                                                                                   |
| Mock créé sans attente (`expects`)                 | Silencieux                         | Silencieux                                                   | Silencieux                         | _Notice_ dans les versions récentes : utiliser `createStub()` | _Notice_ : utiliser `createStub()`                                                                                                                                                                         |
| `expects($this->any())`                            | Disponible                         | Disponible                                                   | Disponible                         | Disponible                                                    | Déprécié progressivement : soft-deprecated depuis PHPUnit 12.5.5, hard-deprecated depuis PHPUnit 13 ; suppression prévue dans PHPUnit 14. : utiliser `createStub()`                                        |
| `with()` sur un stub (`createStub()`)              | Toléré, sans effet de vérification | Toléré, sans effet de vérification                           | Toléré, sans effet de vérification | **Déprécié depuis 12.5.11**                                   | **Ne fonctionne plus** : `with()` uniquement sur un mock (`createMock()` + `expects()`)                                                                                                                    |
| `expectExceptionMessage()` (sous-chaîne)           | Disponible                         | Disponible                                                   | Disponible                         | Disponible                                                    | **Dépréciation douce depuis 13.2** (sans avertissement à l'exécution) : remplacé par `expectExceptionMessageIsOrContains()`, même sens ; `expectExceptionMessageIs()` vérifie le message exact (section 4) |

Règle : **reprendre la syntaxe déjà utilisée dans le projet**, à condition qu'elle soit valide pour la version installée. Les exemples ci-dessous utilisent les attributs (PHPUnit 10+) ; l'équivalent PHPUnit 9 est indiqué quand il diffère.

### Test unitaire ou test d'intégration ?

|                                   | Test unitaire                                    | Test d'intégration / fonctionnel                                |
| --------------------------------- | ------------------------------------------------ | --------------------------------------------------------------- |
| Classe de base                    | `PHPUnit\Framework\TestCase`                     | `KernelTestCase`, `WebTestCase` (Symfony)                       |
| Ce qui est testé                  | Une classe isolée                                | Plusieurs composants réels ensemble (conteneur, Doctrine, HTTP) |
| Dépendances                       | Doublures (stubs, mocks) ou objets simples réels | Services réels                                                  |
| Base de données, réseau, fichiers | Jamais                                           | Possible                                                        |
| Vitesse                           | Millisecondes                                    | Plus lent                                                       |

Les exemples de cette Skill sont des **tests unitaires**. La syntaxe PHPUnit (assertions, exceptions, data providers, doublures, isolation, mutation testing mental) vaut aussi pour les tests d'intégration et fonctionnels ; ce qui leur est propre (Kernel, client HTTP, base de test) est dans les Skills `symfony` et `doctrine`. Si une classe ne peut être testée qu'avec le noyau Symfony, une vraie base ou le réseau, il s'agit d'un test d'intégration : l'écrire comme tel, au lieu de le déguiser en test unitaire à coups de doublures.

### Classes utilisées dans les exemples

Les exemples testent ces deux classes. Leurs règles sont celles écrites dans le code ci-dessous, rien de plus.

```php
namespace App\Pricing;

final class PriceCalculator
{
    public function __construct(private TaxRateProvider $taxRates) {}

    /**
     * Prix TTC en centimes, arrondi au centime le plus proche.
     *
     * @throws \InvalidArgumentException si la quantité est inférieure à 1
     */
    public function totalInCents(int $unitPriceInCents, int $quantity, string $countryCode): int
    {
        if ($quantity < 1) {
            throw new \InvalidArgumentException('La quantité doit être au moins égale à 1.');
        }

        $net = $unitPriceInCents * $quantity;

        return (int) round($net * (1 + $this->taxRates->rateFor($countryCode)));
    }
}

interface TaxRateProvider
{
    /** @throws UnknownCountryException */
    public function rateFor(string $countryCode): float;
}
```

```php
namespace App\Security;

use Symfony\Component\Mailer\MailerInterface;
use Symfony\Component\Mime\Email;

final class PasswordResetService
{
    public function __construct(
        private UserRepository $users,
        private TokenGenerator $tokens,
        private MailerInterface $mailer,
    ) {}

    /** Ne fait rien si l'e-mail est inconnu, pour ne pas révéler quels comptes existent. */
    public function requestReset(string $email): void
    {
        $user = $this->users->findOneByEmail($email);
        if ($user === null) {
            return;
        }

        $token = $this->tokens->generate();
        $user->setResetToken($token);
        $this->users->save($user);

        $this->mailer->send(
            (new Email())
                ->to($user->getEmail())
                ->subject('Réinitialisation de votre mot de passe')
                ->text("Votre code : $token")
        );
    }
}
```

---

## 1. Structure d'un test PHPUnit

**Utilité.** Une structure régulière permet de retrouver un test, de le comprendre et de l'exécuter seul.

**Exemple.**

```php
<?php

namespace App\Tests\Unit\Pricing;                 // miroir de App\Pricing

use App\Pricing\PriceCalculator;
use App\Pricing\TaxRateProvider;
use PHPUnit\Framework\TestCase;

class PriceCalculatorTest extends TestCase        // nom = classe testée + "Test"
{
    private TaxRateProvider $taxRates;
    private PriceCalculator $calculator;

    protected function setUp(): void              // exécuté avant CHAQUE test
    {
        $this->taxRates = $this->createStub(TaxRateProvider::class);
        $this->calculator = new PriceCalculator($this->taxRates);
    }

    public function testItAppliesTheCountryTaxRateToTheNetTotal(): void
    {
        $this->taxRates->method('rateFor')->willReturn(0.20);

        $total = $this->calculator->totalInCents(1000, 3, 'FR');

        self::assertSame(3600, $total);
    }
}
```

**Éléments.**

- Fichier `tests/Unit/Pricing/PriceCalculatorTest.php` qui reflète `src/Pricing/PriceCalculator.php`, selon la convention du projet.
- Une classe de test par classe testée. Elle étend `TestCase`.
- Méthodes de test publiques, de retour `void`, préfixées par `test` ou marquées `#[Test]` (`@test` en PHPUnit 9).
- `setUp()` pour construire l'objet testé à neuf avant chaque test. `tearDown()` est rarement utile en test unitaire, sauf pour restaurer un état statique ou global (section 10).
- `declare(strict_types=1);` et `final` sur la classe de test : suivre les conventions du projet.

**Quand.** Toujours.

**Erreurs fréquentes.**

- Oublier `: void` sur `setUp()` : erreur fatale depuis PHPUnit 8.
- Mettre dans `setUp()` une configuration propre à un seul test. Seul ce qui est commun à tous les tests y va.
- Grouper les tests de plusieurs classes dans un même fichier.

---

## 2. Arrange / Act / Assert

**Utilité.** Chaque test se découpe en trois blocs : préparer, agir, vérifier. On voit alors tout de suite ce qui est testé et ce qui est attendu.

**Exemple.**

```php
public function testItRoundsToTheNearestCent(): void
{
    // Arrange
    $this->taxRates->method('rateFor')->willReturn(0.055);

    // Act
    $total = $this->calculator->totalInCents(199, 1, 'FR');   // 199 × 1.055 = 209.945

    // Assert
    self::assertSame(210, $total);
}
```

Les commentaires `// Arrange` sont facultatifs : une ligne vide entre les blocs suffit souvent.

**Quand.** Dans tous les tests. Avec un mock, l'attente (`expects`) se déclare dans _Arrange_, car elle doit exister avant l'action. Elle est vérifiée automatiquement à la fin du test.

**Erreurs fréquentes.**

- Plusieurs _Act_ dans un même test : c'est en général deux tests à séparer.
- Un _Arrange_ très long : signe que la classe a trop de dépendances, ou qu'il manque une méthode d'aide privée dans le test.
- Calculer la valeur attendue avec la même formule que le code (`$expected = round(199 * 1.055)`). Si la formule est fausse, le test l'est aussi. Écrire la valeur littérale attendue.

---

## 3. Assertions

**Utilité.** L'assertion décide si le test passe. Une assertion précise détecte plus de régressions et donne un message d'échec plus clair.

| Assertion                                 | Vérifie                                                         | À utiliser pour                                                       |
| ----------------------------------------- | --------------------------------------------------------------- | --------------------------------------------------------------------- |
| `assertSame($expected, $actual)`          | `===` : même type et même valeur ; même instance pour un objet  | Scalaires, tableaux ordonnés, identité d'objet. **Choix par défaut.** |
| `assertEquals($expected, $actual)`        | `==` : égalité souple ; objets comparés propriété par propriété | Objets valeur, `DateTimeImmutable`, objets sans identité              |
| `assertEqualsWithDelta($e, $a, $delta)`   | Égalité à une marge près                                        | Nombres flottants                                                     |
| `assertEqualsCanonicalizing($e, $a)`      | Égalité sans tenir compte de l'ordre                            | Tableaux dont l'ordre n'a pas de sens                                 |
| `assertTrue($x)` / `assertFalse($x)`      | `=== true` / `=== false`                                        | Méthodes qui retournent un `bool` (`isExpired()`, `canEdit()`)        |
| `assertNull($x)` / `assertNotNull($x)`    | `=== null`                                                      | Méthodes au retour nullable                                           |
| `assertCount($n, $x)`                     | Nombre d'éléments                                               | Tableaux, `Countable`, collections Doctrine                           |
| `assertInstanceOf(Foo::class, $x)`        | Type de l'objet                                                 | Fabriques, retours typés par une interface                            |
| `assertContains($needle, $array)`         | Présence d'un élément (`===`)                                   | Tableaux                                                              |
| `assertArrayHasKey($key, $array)`         | Présence d'une clé                                              | Tableaux associatifs                                                  |
| `assertStringContainsString($needle, $s)` | Sous-chaîne                                                     | Messages, contenu d'e-mail                                            |
| `assertMatchesRegularExpression($re, $s)` | Motif                                                           | Jetons, formats générés                                               |

Préférer `self::assertSame()` ou `$this->assertSame()` selon le style du projet : les deux fonctionnent.

**Exemple.**

```php
public function testItReturnsOnlyActiveUsers(): void
{
    $active = new User('a@example.com', active: true);
    $inactive = new User('b@example.com', active: false);

    $result = (new UserFilter())->onlyActive([$active, $inactive]);

    self::assertCount(1, $result);
    self::assertSame($active, $result[0]);   // même instance, pas seulement « un User »
}
```

**Erreurs fréquentes.**

- `assertEquals` sur des scalaires : `assertEquals(1, '1')` passe alors que le type retourné est faux. Utiliser `assertSame`.
- `assertTrue($a === $b)` : en cas d'échec, le message dit seulement « false is not true ». `assertSame($b, $a)` affiche les deux valeurs.
- Inverser _attendu_ et _obtenu_ : le premier argument est toujours la valeur attendue.
- Se contenter d'une assertion faible : `assertNotNull($result)` ou `assertInstanceOf(...)` seul, alors que la valeur exacte est connue.
- `assertSame` sur des flottants calculés : utiliser `assertEqualsWithDelta`.

### Vérifier toutes les propriétés significatives d'un résultat

Une assertion précise sur une seule propriété ne suffit pas quand le résultat en a plusieurs. Pour chaque propriété, se demander : « si elle changeait, le comportement serait-il faux pour l'utilisateur ? ». Si oui, l'asserter. Sinon, l'écarter explicitement dans le compte rendu.

| Résultat         | Propriétés à examiner                                                                                       |
| ---------------- | ----------------------------------------------------------------------------------------------------------- |
| Objet `Response` | Classe, code de statut, en-têtes utiles (`Location`, `Cache-Control`, `Content-Type`), contenu              |
| Exception        | Classe, message complet (section 4), code s'il est utilisé                                                  |
| Objet modifié    | Chaque propriété que la méthode doit changer, et celles qu'elle ne doit pas changer                         |
| Collection       | Nombre, ordre s'il a un sens, identité des éléments                                                         |
| Appel sortant    | Chaque argument significatif, y compris ceux à valeur par défaut (section 6 ; Skill `mocking`, section 2.3) |

---

## 4. Gestion des exceptions

**Utilité.** Vérifier que le code refuse les entrées invalides avec la bonne exception et le bon message.

**Exemple.**

```php
public function testItRejectsAZeroQuantity(): void
{
    $this->expectException(\InvalidArgumentException::class);
    $this->expectExceptionMessage('La quantité doit être au moins égale à 1.');

    $this->calculator->totalInCents(1000, 0, 'FR');
}
```

Pour une exception qui vient d'une dépendance, la provoquer avec un stub :

```php
public function testItLetsTheUnknownCountryExceptionPropagate(): void
{
    $this->taxRates->method('rateFor')->willThrowException(new UnknownCountryException('ZZ'));

    $this->expectException(UnknownCountryException::class);

    $this->calculator->totalInCents(1000, 1, 'ZZ');
}
```

Pour vérifier les propriétés de l'exception (code, données métier), l'attraper et faire les assertions ensuite :

```php
try {
    $this->service->transfer($from, $to, 500);
    self::fail('Une InsufficientFundsException était attendue.');
} catch (InsufficientFundsException $e) {
    self::assertSame(500, $e->requestedAmount());
}
```

**Méthodes disponibles.** `expectException()`, `expectExceptionMessage()` (sous-chaîne ; dépréciation douce en PHPUnit 13, voir section 0), `expectExceptionMessageMatches()` (regex), `expectExceptionCode()`, `expectExceptionObject()` (classe, code, et message comparé comme une sous-chaîne).

**Ce que chaque vérification garantit.**

| Vérifier…                       | Moyen                                                                         | Limite                                                                            |
| ------------------------------- | ----------------------------------------------------------------------------- | --------------------------------------------------------------------------------- |
| qu'une exception est levée      | `expectException(ClassePrécise::class)`                                       | `expectException()` accepte aussi les **sous-classes** (comparaison `instanceof`) |
| son type exact                  | `catch`, puis `assertSame(ClasseExacte::class, $e::class)`                    | Utile seulement si une sous-classe serait un comportement différent               |
| une partie de son message       | `expectExceptionMessage()` (sous-chaîne) ou `expectExceptionMessageMatches()` | Un texte ajouté avant ou après passe inaperçu                                     |
| son message exact               | Une des formes de la sous-section « Message exact ou sous-chaîne »            | Sensible aux changements de rédaction                                             |
| son code, sa cause, ses données | `expectExceptionCode()` ; `catch` puis `getPrevious()`, accesseurs métier     | Seulement si c'est contractuel                                                    |

### Exceptions provenant des dépendances

Quand une dépendance lève une exception, la classe testée peut la **propager**, la **transformer** ou l'**intercepter**. Lire le code pour savoir laquelle, puis tester ce comportement-là, en plus du cas où tout fonctionne.

```php
// Propagée : même classe, aucun effet de bord partiel.
$this->taxRates->method('rateFor')->willThrowException(new UnknownCountryException('ZZ'));
$this->expectException(UnknownCountryException::class);
$this->calculator->totalInCents(1000, 1, 'ZZ');

// Transformée : nouvelle classe, message, et cause conservée si le code la passe en $previous.
$original = new TransportException('timeout');
$client->method('send')->willThrowException($original);
try {
    $service->notify($order);
    self::fail('Une NotificationFailed était attendue.');
} catch (NotificationFailed $e) {
    self::assertSame('Notification de la commande 42 impossible.', $e->getMessage());
    self::assertSame($original, $e->getPrevious());
}

// Interceptée : pas d'exception, mais un résultat de repli et l'absence d'effet suivant.
$rates->method('current')->willThrowException(new RateUnavailable());
$mailer->expects($this->never())->method('send');
self::assertEquals(ExchangeResult::unavailable(), $converter->convert(100, 'USD'));   // objet valeur : assertEquals
```

Après une exception, vérifier aussi l'**état** : rien n'a été enregistré à moitié, aucun message n'est parti, l'objet n'est pas resté dans un état incohérent (Skill `mocking`, section 6.4, niveau 2).

### Message exact ou sous-chaîne

`expectExceptionMessage('La quantité doit')` passe si le message réel **contient** ce texte. Un message complété (« … au moins égale à 1. Voir la documentation. »), ou dont une partie variable change (liste de formats, identifiant), peut donc passer sans être détecté.

**Décider message par message.**

- Le message est **contractuel** (renvoyé à un client d'API ou à l'utilisateur, ou porteur d'une donnée calculée comme une liste de valeurs acceptées) : le vérifier **exactement**.
- Seule une **partie** est stable ou contractuelle (message traduit, chemin, identifiant, horodatage) : vérifier cette partie (sous-chaîne ou regex), pas plus.
- Une vérification exacte rend le test plus strict, mais aussi sensible aux changements de rédaction. Ne pas l'imposer à un message purement informatif.
- Le **code** de l'exception (`expectExceptionCode()` ou `assertSame(…, $e->getCode())`) ne se vérifie que s'il fait partie du contrat (code d'erreur métier, statut HTTP porté par l'exception).
- Un projet dont la convention est `expectExceptionMessage()` n'interdit pas une vérification exacte : si le message est contractuel, utiliser une des formes ci-dessous et le signaler dans le compte rendu.

**Formes de vérification exacte, selon la version.**

| Forme                                                                  | Versions                                                                      | Remarque                                                                                                                               |
| ---------------------------------------------------------------------- | ----------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------- |
| `expectException()` + `try/catch` qui vérifie puis relance             | 9 à 13 : n'utilise que `expectException()` et `assertSame()`                  | Portable ; voir l'exemple ci-dessous. Exécuté en 13.4.8                                                                                |
| `expectExceptionMessageMatches('/\A'.preg_quote($message, '/').'\z/')` | 9 à 13 (méthode documentée depuis PHPUnit 8.4 ; exécutée seulement en 13.4.8) | `\A` et `\z` plutôt que `^` et `$` : vérifié en 13.4.8, `/^exact$/` accepte le message `"exact\n"`                                     |
| `expectExceptionMessageIs($message)`                                   | Présente en 13.4.8 (vérifié : comparaison `===`)                              | Version d'introduction non vérifiée : chercher la méthode dans `vendor/phpunit/phpunit/src/Framework/TestCase.php` avant de l'utiliser |

```php
public function testItRejectsAZeroQuantityWithTheExactMessage(): void
{
    $this->expectException(\InvalidArgumentException::class);   // échoue si rien n'est levé

    try {
        $this->calculator->totalInCents(1000, 0, 'FR');
    } catch (\InvalidArgumentException $e) {
        self::assertSame('La quantité doit être au moins égale à 1.', $e->getMessage());

        throw $e;   // relancée : expectException() vérifie aussi la classe
    }
}
```

Si l'assertion du `catch` échoue, c'est elle qui fait échouer le test. Sans le `throw $e`, il faudrait un `self::fail()` dans le `try` (exemple précédent).

**Quand.** Pour chaque `throw` du code testé, et pour chaque exception d'une dépendance que la classe doit laisser passer, transformer ou intercepter.

**Erreurs fréquentes.**

- Appeler `expectException()` **après** l'action : l'exception a déjà interrompu le test, la ligne n'est jamais exécutée.
- Attendre `\Exception::class` : presque n'importe quelle erreur fait alors passer le test. Viser la classe la plus précise.
- Ne pas vérifier le message quand plusieurs `throw` lèvent la même classe : le test peut passer pour la mauvaise raison.
- Croire que `expectExceptionMessage()` fige le message : il vérifie une **sous-chaîne**. Un texte ajouté avant ou après le message ne fait pas échouer le test. Pour un message contractuel, utiliser une vérification exacte (sous-section « Message exact ou sous-chaîne »).
- Mettre du code après l'appel qui lève l'exception : il ne s'exécute jamais.
- `try/catch` sans `self::fail()` dans le `try` : si aucune exception n'est levée, le test passe sans rien vérifier.

---

## 5. Data Providers

**Utilité.** Exécuter le même test avec plusieurs jeux de données, sans dupliquer le code. Chaque jeu apparaît comme un cas distinct dans le rapport.

**Exemple (PHPUnit 10+).**

```php
use PHPUnit\Framework\Attributes\DataProvider;

#[DataProvider('invalidQuantities')]
public function testItRejectsQuantitiesBelowOne(int $quantity): void
{
    $this->expectException(\InvalidArgumentException::class);

    $this->calculator->totalInCents(1000, $quantity, 'FR');
}

public static function invalidQuantities(): iterable
{
    yield 'zéro' => [0];
    yield 'négatif' => [-1];
    yield 'très négatif' => [PHP_INT_MIN];
}
```

**PHPUnit 9 :** remplacer l'attribut par l'annotation `/** @dataProvider invalidQuantities */` et garder la méthode `static`.

Pour quelques valeurs simples, l'attribut `#[TestWith([0])]` (PHPUnit 10+) évite d'écrire une méthode.

**Quand.** Quand plusieurs entrées doivent produire le **même type de résultat** : bornes, valeurs invalides, table de correspondance entrée → sortie.

**Erreurs fréquentes.**

- Méthode non `static` : refusée depuis PHPUnit 10.
- Clés numériques (`[[0], [-1]]`) : en cas d'échec, le rapport affiche « data set #1 ». Nommer chaque cas.
- Mettre des scénarios différents dans un même provider (succès et échec mélangés, avec un booléen `$shouldThrow`). Cela fait un test avec des `if` : écrire deux tests.
- Créer des mocks dans le provider : il s'exécute avant `setUp()` et hors du cycle de vie du test. Passer des valeurs simples et construire les doublures dans le test.

---

## 6. Mock Objects : `createMock()`, `expects()`, `method()`, `with()`

**Utilité.** Un mock vérifie qu'une **interaction** a eu lieu : la classe testée a appelé telle méthode d'une dépendance, avec tels arguments, tel nombre de fois. On l'utilise quand l'appel lui-même est le résultat attendu, en général parce que la méthode ne retourne rien d'observable.

**Exemple.**

```php
public function testItSendsTheResetEmailToTheUser(): void
{
    $user = new User('alice@example.com');

    $users = $this->createStub(UserRepository::class);
    $users->method('findOneByEmail')->willReturn($user);

    $tokens = $this->createStub(TokenGenerator::class);
    $tokens->method('generate')->willReturn('abc123');

    $mailer = $this->createMock(MailerInterface::class);
    $mailer->expects($this->once())
        ->method('send')
        ->with($this->callback(static function (Email $email): bool {
            return $email->getTo()[0]->getAddress() === 'alice@example.com'
                && str_contains($email->getTextBody(), 'abc123');
        }));

    (new PasswordResetService($users, $tokens, $mailer))->requestReset('alice@example.com');
}
```

Vérifier une absence d'appel :

```php
public function testItSendsNothingForAnUnknownEmail(): void
{
    $users = $this->createStub(UserRepository::class);
    $users->method('findOneByEmail')->willReturn(null);

    $mailer = $this->createMock(MailerInterface::class);
    $mailer->expects($this->never())->method('send');

    (new PasswordResetService($users, $this->createStub(TokenGenerator::class), $mailer))
        ->requestReset('unknown@example.com');
}
```

**Éléments.**

- `expects()` : nombre d'appels attendu. `once()`, `never()`, `exactly(n)`, `atLeastOnce()`.
- **`expects($this->any())` est à éviter** : il n'impose aucun nombre d'appels, donc ne vérifie rien. Il est soft-deprecated depuis PHPUnit 12.5.5 et hard-deprecated depuis PHPUnit 13. Sa suppression est prévue dans PHPUnit 14. Si aucune interaction n'a besoin d'être vérifiée, utiliser `createStub()` et configurer directement `method()->willReturn()`.
- `method('nom')` : la méthode concernée.
- `with(...)` : contraintes sur les arguments, une par paramètre, dans l'ordre. **Seuls les arguments contraints sont vérifiés** : un paramètre omis dans `with()`, y compris un paramètre que le code laisse à sa valeur par défaut, peut changer sans faire échouer le test (la décision de le contraindre est traitée dans la Skill `mocking`, section 2.3). Valeur littérale (comparée avec `==`), `identicalTo()`, `isInstanceOf()`, `stringContains()`, `callback()` pour une vérification sur mesure.
- **`with()` s'utilise uniquement sur un mock** créé par `createMock()` et accompagné d'un `expects()`. Sur un stub (`createStub()`), `with()` ne vérifie rien : cet usage est déprécié depuis PHPUnit 12.5.11 et ne fonctionne plus dans PHPUnit 13. Pour qu'un stub renvoie une valeur selon les arguments, utiliser `willReturnMap()` ou `willReturnCallback()` (section 7).

```php
// À éviter : any() ne vérifie rien (soft-deprecated en 12.5.5,
// hard-deprecated en 13, suppression prévue en 14)
$taxRates = $this->createMock(TaxRateProvider::class);
$taxRates->expects($this->any())->method('rateFor')->willReturn(0.20);

// À éviter : with() sur un stub (déprécié en 12.5.11, ne fonctionne plus en 13)
$taxRates = $this->createStub(TaxRateProvider::class);
$taxRates->method('rateFor')->with('FR')->willReturn(0.20);

// Correct : stub simple quand l'appel n'a pas à être vérifié
$taxRates = $this->createStub(TaxRateProvider::class);
$taxRates->method('rateFor')->willReturn(0.20);

// Correct : stub qui répond selon l'argument
$taxRates->method('rateFor')->willReturnMap([['FR', 0.20]]);

// Correct : mock quand l'argument transmis fait partie du comportement à vérifier
$taxRates = $this->createMock(TaxRateProvider::class);
$taxRates->expects($this->once())->method('rateFor')->with('FR')->willReturn(0.20);
```

- `will*()` : ce que le mock renvoie, comme pour un stub.

**Quand.** Effets de bord vers l'extérieur de la classe : envoi d'e-mail, persistance (`save`, `flush`), dispatch d'événement, appel d'API, écriture de log exigée par une règle.

**Erreurs fréquentes.**

- Mocker tout par réflexe. Si la valeur de retour de la classe suffit à vérifier le comportement, un stub suffit et le test est moins fragile.
- `any()` est soft-deprecated depuis PHPUnit 12.5.5 et hard-deprecated depuis PHPUnit 13. Utiliser `createStub()` si aucune interaction ne doit être vérifiée.
- `with()` sur un stub créé par `createStub()` : déprécié depuis PHPUnit 12.5.11, ne fonctionne plus en PHPUnit 13. Passer à `createMock()` + `expects()` si l'argument doit être vérifié, sinon `willReturnMap()` / `willReturnCallback()`.
- Mocker la classe testée elle-même, ou une entité ou un objet valeur : instancier l'objet réel.
- Vérifier chaque appel interne (`exactly(3)` sur un getter) : le test casse au moindre refactoring sans que le comportement ait changé.
- Utiliser `withConsecutive()` : supprimé en PHPUnit 10. Pour plusieurs appels, utiliser `willReturnCallback()` qui capture les arguments (voir la section Spy), ou revoir le découpage du test.
- Mocker une classe concrète `final` : impossible sans extension. Doubler l'interface qu'elle implémente.

### Vérifier les arguments transmis à une dépendance

Un stub configuré avec `method()->willReturn()` répond **quels que soient les arguments reçus**. Il prouve que la dépendance est utilisée, pas qu'elle reçoit les bonnes données. Par exemple, un stub de négociateur de contenu qui renvoie toujours `json` laisse passer un code qui lui transmet le mauvais en-tête `Accept` ou une liste de formats incomplète.

**Règle.** Quand un argument transmis à une dépendance **influence le comportement testé**, vérifier sa valeur :

- arguments à examiner : données métier, identifiants, formats, options, contexte, configuration transmise ;
- vérification au moment de l'appel : mock avec `expects()` et `with()` (bloc « Correct : mock » ci-dessus) ;
- vérification différée, ou plusieurs appels à comparer : capture des arguments (ci-dessous, et section 8 pour un spy complet) ;
- `willReturnMap()` ne vérifie les arguments qu'indirectement : sans correspondance, il renvoie `null`, et l'échec qui en résulte est souvent une erreur de type peu lisible. En PHPUnit 13.4.8, `willReturnStrictMap()` fait échouer le test avec un message clair (« No entry in the value map matched… ») ; sa version d'introduction n'est pas vérifiée : la chercher dans `vendor/` avant de l'utiliser.

**Limites.** Ne pas transformer tous les stubs en mocks : la vérification doit être justifiée par le comportement attendu (Skill `mocking`, sections 2.2 et 10.2). Ne pas contraindre un argument sans intérêt fonctionnel (valeur technique interne, option sans effet sur le scénario) seulement pour rendre le test plus strict.

**Capture des arguments sur plusieurs appels.** Pour une classe hypothétique qui demande le taux de chaque pays d'une commande :

```php
$requestedCountries = [];
$taxRates = $this->createMock(TaxRateProvider::class);
$taxRates->expects($this->exactly(2))
    ->method('rateFor')
    ->willReturnCallback(static function (string $countryCode) use (&$requestedCountries): float {
        $requestedCountries[] = $countryCode;

        return 0.20;
    });

$total = (new OrderTotal($taxRates))->inCents($orderWithLinesForFranceAndBelgium);

self::assertSame(['FR', 'BE'], $requestedCountries);   // ordre et valeurs, vérifiés après l'action
// … plus l'assertion habituelle sur $total
```

Le callback renvoie une valeur fixe choisie pour le scénario : il ne doit pas réimplémenter la règle testée (section 12, « Mock qui recopie le code »). Si l'ordre des appels ne fait pas partie du contrat, comparer avec `assertEqualsCanonicalizing()`.

### Exemples : le test doit échouer si le mauvais argument est transmis

Les classes ci-dessous sont hypothétiques ; seul le principe compte. Dans chaque cas, la question est : « si le code passait une **autre variable disponible** à cet endroit, un test échouerait-il ? ».

```php
// 1. Mauvais identifiant transmis à un repository.
//    Le stub ne répond que pour l'identifiant attendu : un autre identifiant donne null,
//    et l'assertion sur le résultat échoue. La valeur 42 est volontairement différente
//    des autres identifiants du scénario (client 7, ligne 3).
$orders = $this->createStub(OrderRepository::class);
$orders->method('find')->willReturnMap([[42, $order]]);

self::assertSame('Commande 42 annulée', (new CancelOrder($orders))->cancel(orderId: 42, customerId: 7));

// 2. Mauvaise entité transmise à un service : identicalTo() exige la même instance.
$mailer = $this->createMock(OrderMailer::class);
$mailer->expects($this->once())->method('sendConfirmation')->with($this->identicalTo($order));

// 3. Mauvais utilisateur : deux utilisateurs distincts dans le scénario, sinon la mutation
//    « $currentUser remplacé par $order->getOwner() » est indétectable.
$audit = $this->createMock(AuditLog::class);
$audit->expects($this->once())->method('record')->with($this->identicalTo($admin), 'order.refunded', $this->identicalTo($order));

// 4. Mauvais montant ou statut transmis à un service de paiement ou à une API.
//    identicalTo(1990) refuse 1990.0 et '1990' : une valeur littérale seule est comparée avec ==.
$gateway = $this->createMock(PaymentGateway::class);
$gateway->expects($this->once())->method('charge')->with($this->identicalTo(1990), 'EUR', $this->identicalTo('order-42'));
```

**Choisir l'outil.**

| Situation                                                                           | Outil                                                                                          | Remarque                                                                                               |
| ----------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------ |
| Un mauvais argument change le **résultat observable** (valeur retournée, exception) | Stub + `willReturnMap()` (ou `willReturnStrictMap()` si disponible), assertion sur le résultat | Vérifier que le code ne masque pas le `null` renvoyé (repli silencieux) : sinon, passer à un mock      |
| L'argument porte un **effet sortant** (paiement, e-mail, message, audit)            | Mock : `expects()` + `with()`                                                                  | `identicalTo()` pour une instance ou un type strict ; `callback()` pour un objet construit par le code |
| Plusieurs appels, ou des assertions détaillées après l'action                       | Capture avec `willReturnCallback()` (ci-dessus) ou spy                                         | Messages d'échec plus lisibles qu'un gros `callback()`                                                 |
| Réponse qui dépend de l'argument selon une règle simple                             | `willReturnCallback()` qui renvoie des valeurs fixes                                           | Ne jamais y recopier la règle testée                                                                   |

Rappel de version : `with()` sur un stub ne vérifie rien, est déprécié depuis PHPUnit 12.5.11 et ne fonctionne plus en PHPUnit 13 (section 0).

**Valeurs discriminantes.** Un argument ne peut être vérifié que si les valeurs du scénario sont **distinctes** : deux utilisateurs différents, des identifiants différents (pas `1` partout), un montant qui n'est égal à aucune autre valeur disponible (prix unitaire, quantité, frais de port).

### Nombre d'appels : contrat, détail ou performance

`expects($this->exactly(n))` ou `once()` fige le nombre d'appels. Avant de l'écrire, classer l'interaction :

| Nature                                                                                   | Exemple                                                           | Que vérifier                                                                     |
| ---------------------------------------------------------------------------------------- | ----------------------------------------------------------------- | -------------------------------------------------------------------------------- |
| **Interaction contractuelle** : l'appel est l'effet attendu, et le répéter serait un bug | Débiter un paiement, envoyer un e-mail, publier un message        | `once()` (ou `exactly(n)` si n découle de la règle : un e-mail par destinataire) |
| **Détail d'implémentation** : seule la donnée obtenue compte                             | Lectures dans un repository, getters, appels à une horloge, cache | Pas d'`expects()` : stub ou fake, et assertion sur le résultat                   |
| **Contrainte de performance explicite** : la règle exige un nombre de requêtes           | « Une seule requête pour la page », absence de N+1                | Compter en test d'intégration (requêtes réellement exécutées), pas avec un mock  |

Exemple de test fragile : imposer deux appels à `find()` pour un panier de deux produits empêche de passer à un seul `findBy()`, alors que le comportement (le détail du panier) n'a pas changé. Un stub avec `willReturnMap()` et une assertion sur le détail obtenu suffit.

`never()` reste utile pour un effet sortant qui **ne doit pas** se produire (aucun e-mail pour un compte inconnu, aucun débit après une erreur de validation).

---

## 7. Stubs : `createStub()` et `willReturn()`

**Utilité.** Un stub fournit à la classe testée les **données dont elle a besoin** (ses entrées indirectes) sans vérifier comment elles sont demandées. C'est la doublure la plus courante.

**Exemple.**

```php
public function testItAppliesNoTaxWhenTheRateIsZero(): void
{
    $taxRates = $this->createStub(TaxRateProvider::class);
    $taxRates->method('rateFor')->willReturn(0.0);

    $total = (new PriceCalculator($taxRates))->totalInCents(1000, 2, 'XX');

    self::assertSame(2000, $total);
}
```

**Configurations utiles.**

```php
$stub->method('rateFor')->willReturn(0.20);                       // valeur fixe
$stub->method('rateFor')->willReturn(0.20, 0.10);                 // valeurs successives
$stub->method('rateFor')->willReturnMap([['FR', 0.20], ['DE', 0.19]]); // selon les arguments
$stub->method('rateFor')->willReturnCallback(fn (string $c) => $c === 'FR' ? 0.20 : 0.0);
$stub->method('rateFor')->willThrowException(new UnknownCountryException('ZZ'));
```

Sans configuration, une méthode de stub renvoie une valeur par défaut compatible avec son type de retour (`0`, `''`, `false`, `[]`, `null` si nullable, un autre stub pour un objet).

**Quand.** Dépendances qui _fournissent_ quelque chose : repository en lecture, fournisseur de configuration, horloge, générateur de jetons.

**Erreurs fréquentes.**

- Ajouter des assertions sur un stub : impossible avec `createStub()`, et c'est voulu. Si l'appel compte, passer à un mock.
- Compter sur la valeur par défaut d'une méthode non configurée : le test passe « par hasard ». Configurer explicitement ce qui influence le résultat.
- `willReturnMap()` : si aucune ligne ne correspond, PHPUnit renvoie `null`, ce qui peut produire une erreur de type trompeuse. Vérifier que chaque ligne correspond exactement aux arguments réellement passés.
- Configurer dans un stub des méthodes qui ne servent pas au test : du bruit qui laisse croire qu'elles comptent.

---

## 8. Mock, Stub, Spy (et Fake) : les différences

| Doublure | Rôle                                         | Vérifie quoi                                                           | Dans PHPUnit                                                                            |
| -------- | -------------------------------------------- | ---------------------------------------------------------------------- | --------------------------------------------------------------------------------------- |
| **Stub** | Fournir des données à la classe testée       | Rien. Le test vérifie le **résultat** de la classe                     | `createStub()` + `willReturn*()`                                                        |
| **Mock** | Vérifier une interaction                     | L'appel, **déclaré avant** l'action, vérifié automatiquement           | `createMock()` + `expects()`                                                            |
| **Spy**  | Enregistrer les interactions                 | Les appels, **vérifiés après** l'action avec des assertions classiques | Pas d'API dédiée : capture via `willReturnCallback()` ou petite classe écrite à la main |
| **Fake** | Implémentation simplifiée mais fonctionnelle | Rien en soi : remplace une infrastructure                              | Classe écrite à la main (ex. repository en mémoire)                                     |

**Spy natif, sans dépendance.** Capturer les arguments, puis faire les assertions après l'action :

```php
public function testTheResetEmailContainsTheGeneratedToken(): void
{
    $sent = [];
    $mailer = $this->createMock(MailerInterface::class);
    $mailer->expects($this->once())
        ->method('send')
        ->willReturnCallback(static function (Email $email) use (&$sent): void {
            $sent[] = $email;
        });

    // usersReturning() et tokensReturning() : méthodes d'aide privées du test qui créent les stubs
    $service = new PasswordResetService($this->usersReturning(new User('alice@example.com')), $this->tokensReturning('abc123'), $mailer);

    $service->requestReset('alice@example.com');

    self::assertSame('Réinitialisation de votre mot de passe', $sent[0]->getSubject());
    self::assertStringContainsString('abc123', $sent[0]->getTextBody());
}
```

Les messages d'échec sont plus clairs qu'avec un gros `callback()` dans `with()`, qui ne dit que « failed asserting that callback returns true ».

**Fake.** Pour un repository sollicité plusieurs fois dans un scénario, une implémentation en mémoire est souvent plus lisible qu'un empilement de stubs :

```php
final class InMemoryUserRepository implements UserRepository
{
    /** @var array<string, User> */
    private array $users = [];

    public function save(User $user): void { $this->users[$user->getEmail()] = $user; }
    public function findOneByEmail(string $email): ?User { return $this->users[$email] ?? null; }
}
```

On vérifie ensuite l'**état** final (`$repo->findOneByEmail(...)->getResetToken()`) au lieu des appels. Un fake doit rester trivial : s'il contient de la logique, il lui faut ses propres tests.

**Choisir.**

1. Le résultat de la méthode suffit à prouver le comportement → **stub** (ou objet réel).
2. Le comportement _est_ un appel sortant sans valeur de retour → **mock**.
3. Il faut inspecter en détail ce qui a été envoyé → **spy**.
4. La dépendance est un stockage manipulé plusieurs fois → **fake**.

Prophecy et Mockery proposent des spies, mais ce sont des dépendances supplémentaires. Ne les utiliser que si le projet les emploie déjà.

---

## 9. Nommage

**Utilité.** Le nom d'un test est la première chose lue quand il échoue. Il doit dire quel comportement est cassé, sans ouvrir le code.

**Conventions.**

- Classe : `<ClasseTestée>Test`, dans un namespace qui reflète celui de la classe.
- Méthode : décrit le **comportement** et la **condition**, pas la méthode appelée.

| Mauvais               | Bon                                             |
| --------------------- | ----------------------------------------------- |
| `testTotalInCents()`  | `testItAppliesTheCountryTaxRateToTheNetTotal()` |
| `testException()`     | `testItRejectsAZeroQuantity()`                  |
| `testRequestReset2()` | `testItSendsNothingForAnUnknownEmail()`         |
| `testOk()`            | `testItRoundsToTheNearestCent()`                |

Formes courantes : `testItDoesXWhenY`, `test_it_does_x_when_y` (snake_case), ou `#[Test] public function it_does_x_when_y()`. Suivre celle du projet.

- Doublures : nommées d'après leur rôle (`$mailer`, `$taxRates`), pas `$mock1` ou `$stubRepo`.
- Cas de data provider : clés en langage naturel (`'quantité négative'`).

**Erreurs fréquentes.**

- Noms numérotés ou génériques.
- Nom qui ne correspond plus au test après une modification.
- Nom qui décrit l'implémentation (`testItCallsRoundFunction`) au lieu du comportement.

---

## 10. Isolation et indépendance des tests

**Utilité.** Chaque test doit donner le même résultat seul, dans n'importe quel ordre, et à n'importe quel moment. Sinon, un échec ne dit plus rien de fiable.

**Règles.**

- Reconstruire l'objet testé et ses doublures dans `setUp()` ou dans le test, jamais dans une propriété `static` partagée.
- Aucune dépendance entre tests. `#[Depends]` existe mais est à éviter en test unitaire.
- En test unitaire : aucun accès réel à la base, au réseau, au système de fichiers, aux variables d'environnement ou à l'heure système. En intégration et en fonctionnel, ces ressources sont permises si elles sont contrôlées et isolées (base de test dédiée, répertoire temporaire propre au test), et les règles d'état global ci-dessous s'appliquent d'autant plus.
- Rendre le temps et l'aléatoire contrôlables : la classe doit les recevoir par injection (horloge, générateur), et le test fournit un stub.

**Exemple : le temps.**

Classe testée : elle reçoit une horloge injectée (PSR-20 `Psr\Clock\ClockInterface`, ou celle du projet).

```php
final class ResetTokenValidator
{
    public function __construct(private ClockInterface $clock) {}

    /** Un jeton est valable une heure exactement après sa création. */
    public function isExpired(ResetToken $token): bool
    {
        return $this->clock->now() > $token->createdAt()->modify('+1 hour');
    }
}
```

Tests : l'heure « actuelle » est fixée par le stub, des deux côtés de la limite.

```php
public function testATokenIsStillValidExactlyOneHourAfterCreation(): void
{
    $clock = $this->createStub(ClockInterface::class);
    $clock->method('now')->willReturn(new \DateTimeImmutable('2025-01-01 12:00:00'));
    $token = new ResetToken('abc', createdAt: new \DateTimeImmutable('2025-01-01 11:00:00'));

    self::assertFalse((new ResetTokenValidator($clock))->isExpired($token));
}

public function testATokenIsExpiredOneSecondAfterTheHour(): void
{
    $clock = $this->createStub(ClockInterface::class);
    $clock->method('now')->willReturn(new \DateTimeImmutable('2025-01-01 12:00:01'));
    $token = new ResetToken('abc', createdAt: new \DateTimeImmutable('2025-01-01 11:00:00'));

    self::assertTrue((new ResetTokenValidator($clock))->isExpired($token));
}
```

Si le projet utilise déjà `symfony/clock`, son `MockClock` convient aussi. Ne pas ajouter la dépendance seulement pour les tests.

### État statique et global

Certaines méthodes modifient un état partagé par tout le processus PHP, donc par tous les tests qui s'exécutent après : registre statique, cache statique, singleton, variable globale, configuration partagée (locale par défaut, fuseau horaire, `ini_set()`). Avant d'appeler une méthode de framework ou de bibliothèque, lire dans `vendor/` si elle écrit dans une propriété `static` (exemple Symfony : `Request::setFormat()`, Skill `symfony`, section 3.9).

**Règles.**

- Restaurer l'état initial après le test, **même si le test échoue** : `tearDown()` (appelé même en cas d'échec : vérifié dans le code de PHPUnit 13.4.8, `TestCase.php`) ou `try/finally` limité au test concerné.
- **Sauvegarder puis restaurer** l'état exact quand l'API le permet. Ne pas réinitialiser arbitrairement (vider tout le registre) : d'autres tests ou le bootstrap ont pu y enregistrer des valeurs.
- Un nom unique (`apiptestcustom`) évite certaines collisions mais ne rend pas le test indépendant : l'état modifié reste visible des tests suivants, et le test peut dépendre de ce que les précédents ont laissé.
- Si l'API publique ne permet pas de restaurer l'état exact, ne pas inventer de méthode : choisir la stratégie la moins polluante (voir la Skill du framework concerné) et signaler la limite dans le compte rendu.
- Vérifier que le test passe **seul**, dans la **suite** concernée et en **ordre aléatoire**.

**États globaux courants et leur restauration.**

| État                                      | Exemples                                            | Sauvegarder puis restaurer                                                                                                                                                                                        |
| ----------------------------------------- | --------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Registres et caches statiques, singletons | Propriété `static` d'une classe, `getInstance()`    | Par l'API de la classe ; sinon stratégie de la Skill du framework (Symfony : section 3.9)                                                                                                                         |
| Variables d'environnement                 | `putenv()`, `$_ENV`, `$_SERVER`                     | Les **trois** sources si le code ou le framework les lit (le Dotenv de Symfony lit `$_ENV` et `$_SERVER`) ; supprimer une variable que le test a ajoutée (`putenv('NOM')`, `unset()`) au lieu de la mettre à vide |
| Date et heure                             | `date_default_timezone_set()`, horloge globale      | Fuseau d'origine lu par `date_default_timezone_get()` ; préférer une horloge injectée (exemple ci-dessus). `ClockMock` de `symfony/phpunit-bridge` seulement s'il est déjà utilisé par le projet                  |
| Locale et configuration PHP               | `setlocale()`, `\Locale::setDefault()`, `ini_set()` | Valeur précédente (`setlocale(LC_ALL, 0)`, `\Locale::getDefault()`, valeur renvoyée par `ini_set()`)                                                                                                              |
| Session                                   | `$_SESSION`, session PHP native                     | En test unitaire, une session neuve par test (`new Session(new MockArraySessionStorage())` avec HttpFoundation) ; jamais `session_start()`                                                                        |
| Ressources partagées                      | Fichier ou dossier à chemin fixe, port, base        | Chemin unique par test (`sys_get_temp_dir()` + `uniqid()`), supprimé dans `tearDown()` ; un chemin fixe entre en collision en exécution parallèle                                                                 |

`tearDown()` s'exécute aussi quand `setUp()` a échoué (vérifié dans `TestCase::runBare()` de PHPUnit 9.5.13 : les méthodes `after` sont appelées dès que les prérequis du test sont satisfaits). Il peut donc tourner **avant** que la sauvegarde ait été faite : faire la sauvegarde en premier dans `setUp()`, et tester sa présence (`isset()`) avant de restaurer.

**Exemple.** Avec une classe dont le registre se lit et se remplace en entier (l'API de sauvegarde et de restauration dépend de la classe : la lire dans `vendor/`) :

```php
private array $savedFormats;

protected function setUp(): void
{
    $this->savedFormats = FormatRegistry::all();    // avant toute modification
}

protected function tearDown(): void
{
    FormatRegistry::replaceAll($this->savedFormats); // même si le test a échoué
}

public function testItResolvesACustomFormat(): void
{
    FormatRegistry::register('custom', 'application/vnd.custom+json');

    self::assertSame('custom', (new FormatResolver())->formatFor('application/vnd.custom+json'));
}
```

Si un seul test modifie l'état, un `try { … } finally { FormatRegistry::replaceAll($saved); }` dans ce test suffit.

**Quand.** Toujours. Pour vérifier, lancer la suite dans un ordre aléatoire : `vendor/bin/phpunit --order-by=random` (ou `executionOrder="random"` dans la configuration XML).

**Erreurs fréquentes.**

- `new \DateTimeImmutable()` ou `time()` dans le code testé : le test dépend de l'heure d'exécution. C'est un problème de testabilité à signaler.
- État statique (singleton, cache statique, registre) qui fuit d'un test à l'autre : le restaurer (sous-section « État statique et global »).
- Test qui passe seul mais échoue dans la suite, ou l'inverse : signe d'un état partagé.
- Fichiers temporaires non supprimés : en test unitaire, il ne devrait pas y en avoir.

---

## 11. Cas nominaux, limites et erreurs

**Utilité.** Le cas nominal prouve que la fonctionnalité marche. Les bugs se trouvent surtout dans les cas limites et dans la gestion d'erreurs.

**Méthode.** Pour chaque méthode publique, lire le code et dériver les scénarios de ses branches et de ses types :

| Catégorie             | Où les trouver                                                                                  | Exemples pour `totalInCents()`                                                                                                                                                                                                        |
| --------------------- | ----------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Nominal**           | Le chemin principal                                                                             | 3 articles à 10 €, TVA 20 % → 3600                                                                                                                                                                                                    |
| **Limites**           | Bornes des conditions (`<`, `<=`), valeurs neutres, arrondis, collections vides ou à un élément | Quantité = 1 (plus petite valeur valide) ; quantité = 0 (première valeur invalide) ; prix = 0 ; taux = 0 ; arrondi à .5                                                                                                               |
| **Erreurs**           | Chaque `throw`, chaque retour `null`, chaque exception de dépendance                            | Quantité < 1 → `InvalidArgumentException` ; pays inconnu → `UnknownCountryException` propagée                                                                                                                                         |
| **Entrées piégeuses** | Comparaisons de chaînes, formats, normalisations                                                | Valeur attendue contenue ailleurs qu'au début ou à la fin ; casse différente ; préfixe partiel ; chaîne vide ; doublons ; variantes de format issues de la configuration réelle (par exemple `fr-FR`, `FR`, `pt_BR` pour des locales) |

**Exemple : tester les deux côtés d'une borne.**

```php
public function testItAcceptsTheMinimumQuantity(): void
{
    $this->taxRates->method('rateFor')->willReturn(0.0);

    self::assertSame(1000, $this->calculator->totalInCents(1000, 1, 'FR'));
}

// testItRejectsQuantitiesBelowOne() (section 5) couvre 0 et les valeurs négatives
```

Si le code utilisait `<=` au lieu de `<`, seul le test sur la quantité 1 le détecterait.

**Erreurs fréquentes.**

- Tester uniquement le cas nominal.
- Tester une seule valeur d'un côté de la borne.
- **Inventer** un cas limite qui suppose une règle absente du code (par exemple « une quantité supérieure à 100 doit être refusée »). Si une règle semble manquer, c'est une question à poser, pas un test à écrire.
- Écrire un test qui documente un comportement manifestement faux sans le signaler.

---

## 12. Repérer les tests fragiles, inutiles ou trompeurs

Un test qui passe ne prouve rien tant qu'on n'a pas vérifié qu'il **échouerait** si le comportement était cassé.

### Test de mutation à la main

Pour chaque test, imaginer une modification plausible du code et se demander si le test échouerait. Si aucun test n'échoue, le comportement n'est pas couvert. La méthode, le catalogue des mutations et le format du rapport sont dans la section 13.

### Symptômes et corrections

| Symptôme                         | Exemple                                                                   | Pourquoi c'est un problème                                           | Correction                                                  |
| -------------------------------- | ------------------------------------------------------------------------- | -------------------------------------------------------------------- | ----------------------------------------------------------- |
| **Aucune assertion réelle**      | Appeler la méthode et vérifier seulement qu'aucune exception n'est levée  | Passe même si le résultat est faux. PHPUnit le signale comme _risky_ | Vérifier le résultat ou l'effet                             |
| **Tautologie**                   | `$stub->method('x')->willReturn(5); self::assertSame(5, $stub->x());`     | Teste la doublure, pas le code                                       | Tester la classe qui utilise la dépendance                  |
| **Valeur attendue recopiée**     | Lancer le code, copier sa sortie dans `assertSame`                        | Fige un éventuel bug comme « attendu »                               | Déduire la valeur attendue de la règle, à la main           |
| **Assertion trop faible**        | `assertNotNull($total)`, `assertIsArray($result)`                         | Presque n'importe quelle implémentation passe                        | Valeur exacte avec `assertSame`                             |
| **Sur-spécification**            | `expects($this->exactly(2))->method('getEmail')`                          | Casse au refactoring sans changement de comportement                 | Ne vérifier que les interactions qui font partie du contrat |
| **Accès au privé**               | `ReflectionMethod::setAccessible()`, lecture de propriétés privées        | Lie le test à l'implémentation                                       | Passer par l'API publique                                   |
| **Logique dans le test**         | `if`, boucles, calcul de l'attendu                                        | Le test peut avoir ses propres bugs                                  | Valeurs littérales, data provider                           |
| **Mock qui recopie le code**     | Un `willReturnCallback()` qui réimplémente la règle testée                | Le test vérifie le code contre lui-même                              | Valeurs fixes choisies pour le scénario                     |
| **Dépendance à l'environnement** | Heure système, `rand()`, ordre des tests, fichier local                   | Échecs intermittents                                                 | Injection et stubs (section 10)                             |
| **`expectException` trop large** | `expectException(\Exception::class)`                                      | Passe pour une erreur sans rapport                                   | Classe et message précis                                    |
| **Test inutile**                 | Tester un getter ou un constructeur sans logique, ou du code du framework | Coût de maintenance sans bénéfice                                    | Le couvrir indirectement par un test de comportement        |

### Les avertissements de PHPUnit sont des indices

- **Risky test** : le test n'a fait aucune assertion.
- **Notice** sur un mock sans attentes : utiliser `createStub()`.
- **Deprecation** : syntaxe qui ne fonctionnera plus à la prochaine version majeure.

Depuis PHPUnit 10, le détail de ces avertissements s'affiche avec les options `--display-*` (par exemple `--display-deprecations`, `--display-notices`) ; consulter `vendor/bin/phpunit --help` pour la liste exacte de la version installée. Ne pas les masquer : les corriger.

---

## 13. Mutation testing mental

**Utilité.** Prouver, sans modifier le code, que chaque comportement important ferait échouer au moins un test s'il était cassé. Une mutation est une modification incorrecte mais plausible du code testé.

**Profondeur proportionnée.**

- **Analyse complète** (méthode et tableau ci-dessous) pour une classe qui contient une logique métier, des conditions, des branches ou des interactions avec des dépendances.
- **Analyse légère** pour un DTO, des getters et setters ou une classe simple : quelques mutations clés (valeur retournée, propriété affectée), citées en une ou deux phrases, sans tableau exhaustif.
- Ne pas inventer de mutations artificielles pour remplir le tableau. Retenir les modifications qui pourraient introduire une régression réelle : une faute de frappe, un refactoring maladroit, une condition simplifiée à tort.

**Méthode.**

1. **Lister les points de décision** du code testé : conditions, retours anticipés, valeurs calculées, littéraux qui portent un comportement (nom de route, clé, statut, message), appels sortants et leurs arguments, exceptions.
2. **Pour chacun**, écrire le comportement attendu, puis une à trois mutations plausibles tirées du catalogue.
3. **Pour chaque mutation**, nommer le test et l'**assertion précise** qui échoueraient, en suivant les valeurs du test à travers le code muté. « Probablement détectée » n'est pas une réponse.
4. **Classer** chaque mutation dans une seule catégorie. Les catégories sont exclusives :
   - **Tuée** : un test échoue ; le test et l'assertion sont nommés.
   - **Survivante** : aucun test n'échoue.
   - **Équivalente** : le comportement observable ne change pas ; la raison est donnée (par exemple, supprimer un `array_unique` sur une liste lue jusqu'à la première correspondance).
   - **Hors périmètre** : la mutation ne peut être détectée par aucun test du périmètre analysé, à cause de son niveau (configuration du conteneur ou requête SQL face à des tests unitaires seulement) ou d'une dépendance impossible à remplacer (SDK externe instancié dans le code) ; la raison et le type de test adapté sont donnés. Une mutation détectée par un test d'intégration ou fonctionnel du périmètre est **tuée**, pas hors périmètre.
5. **Traiter les survivantes** : ajouter un test ou une assertion si le comportement est déductible du code ; sinon, poser la question ou signaler la limite. Refaire l'analyse des lignes concernées après chaque modification.
6. **Rapporter.**
   - Un tableau `# | Mutation | Catégorie | Test et assertion | Justification`, avec **une ligne par mutation** (pas de sous-lignes non numérotées).
   - Le tableau est la **source de vérité** : le décompte (tuées, survivantes, équivalentes, hors périmètre, total) se calcule en comptant ses lignes, et le total est égal au nombre de lignes.
   - Le résumé reprend exactement ces chiffres. Recompter avant d'écrire le résumé.
   - Indiquer « mutations raisonnées, non exécutées », sauf si elles ont réellement été exécutées. Ne jamais présenter une mutation raisonnée comme exécutée.

**Exécution réelle.** Le code métier n'est jamais modifié pour tester une mutation, même temporairement. Si le projet utilise déjà Infection, il automatise cette vérification. Ne pas l'ajouter sans accord.

**Catalogue de mutations.**

| Famille                       | Mutations                                                                                                                                                                                                                                                  |
| ----------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Conditions                    | Inverser une condition (`<` → `<=`, `===` → `!==`) ; forcer une condition à vrai ou à faux ; `&&` ↔ `\|\|` ; supprimer une clause                                                                                                                          |
| Valeurs numériques            | Décaler une constante ou une borne de 1 ; `+` ↔ `-`, `*` ↔ `/` ; supprimer une multiplication par la quantité ; supprimer un arrondi ou une conversion en centimes ; `int` ↔ `float`                                                                       |
| Valeurs retournées et statuts | Remplacer une valeur de retour par `null`, `0`, `''`, `[]` ou `true` ; renvoyer ou affecter un autre statut (`paid` ↔ `pending`, état `1` ↔ `2`)                                                                                                           |
| Arguments transmis            | Passer une autre variable disponible : autre identifiant, autre entité, autre utilisateur (courant ↔ propriétaire), autre tenant ou contexte, autre montant ; omettre un argument optionnel significatif (section 6, « Exemples : le test doit échouer… ») |
| Collections                   | Ignorer le premier ou le dernier élément ; ne traiter qu'un élément ; ne pas dédoublonner ; inverser un tri ; écraser au lieu d'ajouter (`=` au lieu de `[] =` ou `+=`) ; ne pas retirer un élément                                                        |
| Permissions                   | Supprimer un contrôle d'accès ou de propriété ; inverser `isGranted()` ; vérifier le mauvais rôle ; comparer l'utilisateur courant à lui-même                                                                                                              |
| Persistance Doctrine          | Supprimer `persist()` ou `flush()` ; ne renseigner que le côté inverse d'une relation ; supprimer un filtre (`andWhere`) ou une jointure ; inverser un tri (détection en intégration, Skill `doctrine`)                                                    |
| Validation Symfony            | Supprimer une contrainte (`NotBlank`, `Length`, `Email`, `UniqueEntity`) ; changer une borne ; ne plus vérifier `isValid()` avant de traiter un formulaire (détection en intégration ou fonctionnel)                                                       |
| Littéraux                     | Changer un littéral qui porte un comportement : nom de route, clé de paramètre, code de statut, message                                                                                                                                                    |
| Opérateurs PHP                | `?:` ↔ `??` ; supprimer un cast ; `in_array` strict → non strict ; supprimer `array_unique`, `array_unshift`, `array_values` ; inverser l'ordre d'un `array_merge`                                                                                         |
| Chaînes                       | `startsWith` / `str_starts_with` → `contains` / `str_contains` ; supprimer `ignoreCase()`, `strtolower()` ou `trim()` ; préfixe ↔ suffixe                                                                                                                  |
| Appels                        | Supprimer un appel (`save()`, `send()`) ; passer une autre variable disponible ; ajouter ou modifier un argument à valeur par défaut ; dupliquer l'appel                                                                                                   |
| Exceptions                    | Supprimer un `throw` ; changer la classe ; modifier ou compléter le message                                                                                                                                                                                |
| Symfony                       | Autre classe de réponse ; autre code de statut de redirection ; oublier `setResponse()` ; inverser `isMainRequest()` ; changer le nom d'événement, de méthode ou la priorité dans `getSubscribedEvents()` (Skill `symfony`, sections 3.4 et 3.9)           |

Pour les requêtes Doctrine (filtre supprimé, tri inversé, limite décalée de 1), les mutations se détectent en test d'intégration (Skill `doctrine`).

---

## Liste de contrôle avant de rendre un test

- [ ] La syntaxe correspond à la version de PHPUnit installée et aux conventions du projet.
- [ ] Le niveau est le bon : test unitaire avec `TestCase` et aucune ressource externe ; ou test d'intégration / fonctionnel assumé comme tel, sur des ressources contrôlées et isolées (Skills `symfony` et `doctrine`).
- [ ] Le nom décrit un comportement et une condition.
- [ ] Arrange / Act / Assert distincts, une seule action.
- [ ] La valeur attendue est littérale et déduite de la règle, pas de la sortie du code.
- [ ] Assertions les plus précises possible (`assertSame` par défaut), sur toutes les propriétés significatives du résultat (section 3).
- [ ] Stub pour les entrées, mock seulement pour les interactions qui comptent.
- [ ] Chaque argument transmis à une dépendance qui influence le comportement testé est vérifié (mock avec `with()` ou capture), pas seulement stubbé, avec des valeurs discriminantes (section 6).
- [ ] Aucun nombre d'appels figé sans valeur contractuelle (section 6, « Nombre d'appels »).
- [ ] Les exceptions des dépendances sont couvertes : propagées, transformées ou interceptées, selon le code (section 4).
- [ ] Chaque message d'exception contractuel est vérifié exactement ; les autres, sur leur partie stable (section 4).
- [ ] Seule l'API publique est utilisée.
- [ ] Cas nominal, bornes des deux côtés, et chaque chemin d'erreur couverts.
- [ ] Le test échouerait si le comportement était cassé : mutation testing mental fait (section 13), avec une profondeur adaptée à la classe ; en analyse complète, décompte cohérent avec le tableau ; chaque survivante traitée ou signalée.
- [ ] Le test passe seul et en ordre aléatoire ; tout état statique ou global modifié est restauré (section 10).
