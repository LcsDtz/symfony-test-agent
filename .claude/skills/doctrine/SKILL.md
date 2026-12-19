---
name: doctrine
description: Référence technique sur Doctrine ORM et DBAL appliquée aux tests PHP/Symfony. À utiliser pour analyser une entité, un repository, un service utilisant EntityManager, une requête DQL ou QueryBuilder, des relations Doctrine, des transactions, des migrations ou des problèmes de persistance, et pour décider entre un test unitaire avec doublures et un test d'intégration avec une vraie base de données. Couvre les concepts Doctrine ORM 2.x et 3.x, DBAL 3.x et 4.x, en vérifiant toujours les versions installées.
---

# Doctrine ORM et DBAL : comprendre et tester

Cette référence explique comment Doctrine fonctionne réellement, et ce que cela implique pour les tests : ce qu'un test unitaire peut prouver, et ce qui exige une vraie base de données.

**Liens avec les autres Skills.**

- Syntaxe PHPUnit (stubs, mocks, assertions, data providers, fakes) : Skill `phpunit`.
- Bases de `KernelTestCase`, conteneur de test, environnement `test` : Skill `symfony`.

Cette Skill ne répète pas ces sujets. Chaque notion suit le plan : **explication**, **exemple**, **impact sur les tests**, **quand l'utiliser**, **erreurs fréquentes**.

---

## 1. Reconnaissance de Doctrine dans le projet

**Règle : ne jamais supposer une version ni une configuration.** Plusieurs API ont changé ou disparu entre ORM 2 et 3, et entre DBAL 3 et 4. Toujours vérifier avant d'écrire du code.

### 1.1 Versions installées

Dans `composer.lock` (et non `composer.json`, qui ne donne que des contraintes), chercher :

| Paquet                                                                                | Rôle                                                                              |
| ------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------- |
| `doctrine/orm`                                                                        | ORM : entités, EntityManager, DQL                                                 |
| `doctrine/dbal`                                                                       | Couche d'accès à la base : connexions, SQL, types                                 |
| `doctrine/doctrine-bundle`                                                            | Intégration Symfony : configuration, `ServiceEntityRepository`, `ManagerRegistry` |
| `doctrine/doctrine-migrations-bundle`                                                 | Migrations                                                                        |
| `doctrine/collections`                                                                | `Collection`, `ArrayCollection`, `Criteria`                                       |
| `doctrine/doctrine-fixtures-bundle`, `zenstruck/foundry`, `dama/doctrine-test-bundle` | Outillage de test éventuel (section 8)                                            |

Commande utile : `composer show doctrine/orm doctrine/dbal doctrine/doctrine-bundle`.

### 1.2 Différences de versions qui changent l'écriture du code ou des tests

| Sujet                                   | ORM 2.x                                                                         | ORM 3.x                                                                                         |
| --------------------------------------- | ------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------- |
| Mapping par annotations (`@ORM\Entity`) | Supporté (déprécié dans les dernières 2.x)                                      | **Supprimé**                                                                                    |
| Mapping YAML                            | Supporté (déprécié)                                                             | **Supprimé**                                                                                    |
| Mapping par attributs PHP 8 / XML       | Supporté                                                                        | Supporté                                                                                        |
| `EntityManager::transactional()`        | Disponible (déprécié en faveur de `wrapInTransaction()` dans les dernières 2.x) | **Supprimé** : `wrapInTransaction()`                                                            |
| `EntityManager::merge()`                | Disponible (déprécié)                                                           | **Supprimé** : son appel provoque une erreur de méthode inexistante                             |
| `flush($entity)`                        | Accepté (déprécié)                                                              | **Ne cible plus une entité individuelle** : `flush()` traite toujours toutes les entités gérées |
| `clear(Entity::class)` (vidage partiel) | Accepté (déprécié)                                                              | **Plus supporté** : seul le vidage complet `clear()` est possible                               |
| `Query::iterate()`                      | Disponible (déprécié)                                                           | **Supprimé** : `toIterable()`                                                                   |
| Politique de suivi `NOTIFY`             | Disponible                                                                      | **Supprimée**                                                                                   |
| `detach()`                              | Disponible                                                                      | Disponible                                                                                      |

| Sujet                                                                                               | DBAL 3.x                                                                              | DBAL 4.x                      |
| --------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------- | ----------------------------- |
| `executeQuery()`, `executeStatement()`, `fetchAssociative()`, `fetchAllAssociative()`, `fetchOne()` | Disponibles                                                                           | Disponibles                   |
| `query()`, `exec()`, `executeUpdate()`                                                              | Dépréciés                                                                             | **Supprimés**                 |
| `ParameterType`, `ArrayParameterType`, `LockMode`                                                   | Classes à constantes                                                                  | **Enums PHP**                 |
| Tableaux de paramètres (`IN (...)`)                                                                 | `ArrayParameterType::INTEGER` (3.6+) ou `Connection::PARAM_INT_ARRAY` (anciennes 3.x) | `ArrayParameterType::INTEGER` |
| `Connection::transactional()`                                                                       | Disponible                                                                            | Disponible                    |

Si une méthode n'apparaît pas dans ces tableaux, vérifier son existence dans le code source de `vendor/doctrine/` ou dans la documentation de la version installée avant de l'utiliser.

### 1.3 Configuration

- **`config/packages/doctrine.yaml`** : connexions (`dbal.url` ou `dbal.connections`), plusieurs EntityManagers éventuels (`orm.entity_managers`), mappings (`orm.mappings` : type, dossier, préfixe de namespace).
- **Blocs `when@test`** : souvent un `dbname_suffix` (par exemple `_test`) pour que l'environnement de test utilise une base distincte.
- **`.env`, `.env.test`, `.env.test.local`** : `DATABASE_URL` par environnement. Le moteur (`mysql`, `postgresql`, `sqlite`…) et sa version (`serverVersion`) s'y lisent.
- **Plusieurs connexions ou EntityManagers** : identifier lequel gère l'entité testée avant d'écrire un test d'intégration.

### 1.4 Mapping et conventions

- **Type de mapping** : attributs `#[ORM\...]` dans les entités, annotations `@ORM\...` (anciens projets en ORM 2), fichiers XML (`config/doctrine/*.orm.xml` ou dossier configuré), YAML (ORM 2 uniquement).
- **Emplacement des entités** : pas forcément `src/Entity` ; lire `orm.mappings`.
- **Conventions du projet** : repositories qui étendent `ServiceEntityRepository` ou classes dédiées derrière une interface ; méthodes `save()`/`remove()` dans le repository (générées par MakerBundle dans certaines versions) ou `flush()` dans les services ; identifiants entiers ou UUID ; constructeurs d'entité avec ou sans arguments.

**Erreurs fréquentes.**

- Utiliser `transactional()` dans les anciennes versions de Doctrine ORM 2.x. Depuis ORM 2.10, préférer `wrapInTransaction()`, qui est également la méthode à utiliser en ORM 3.x. `transactional()` est supprimée en ORM 3.x.
- Supposer que la base de test est SQLite parce que c'est « l'habitude » : lire `.env.test`.
- Ignorer qu'il existe plusieurs EntityManagers et tester avec le mauvais.

---

## 2. Architecture Doctrine

### 2.1 EntityManager

**Explication.** L'EntityManager (`Doctrine\ORM\EntityManagerInterface`) est le point d'entrée de l'ORM : il charge les entités (`find`, repositories, DQL), enregistre les changements à écrire (`persist`, `remove`) et les envoie à la base (`flush`).

**Impact sur les tests.** C'est l'objet que les tests unitaires sont tentés de mocker. Un mock d'EntityManager ne simule aucun de ses mécanismes réels (identity map, détection des changements, cascades, contraintes SQL).

### 2.2 UnitOfWork

**Explication.** L'EntityManager délègue à l'UnitOfWork le suivi de chaque entité : son état, ses données d'origine, les opérations en attente. Au `flush()`, l'UnitOfWork calcule les changements et produit les `INSERT`, `UPDATE` et `DELETE` dans le bon ordre, dans une transaction.

```php
$uow = $em->getUnitOfWork();
$state = $uow->getEntityState($order);   // UnitOfWork::STATE_NEW, STATE_MANAGED, STATE_DETACHED, STATE_REMOVED
```

**Impact sur les tests.** Pour un service ou un repository ordinaire, l'UnitOfWork est un détail d'implémentation : le test ne doit pas en dépendre, et vérifie plutôt le résultat en base. Ce n'est plus vrai quand **le code testé utilise lui-même l'UnitOfWork** : un listener `onFlush` qui lit les changements avec `getScheduledEntityUpdates()` et `getEntityChangeSet()`, ou qui appelle `computeChangeSet()` / `recomputeSingleEntityChangeSet()`, en fait son contrat. Doubler l'UnitOfWork est alors légitime en test unitaire, en complément d'un test d'intégration (section 7.3).

### 2.3 Identity Map

**Explication.** Pour un EntityManager donné, une ligne de base n'est représentée que par **un seul objet PHP**. Charger deux fois la même entité renvoie la même instance, sans seconde requête pour `find()`.

```php
$a = $em->find(Order::class, 42);
$b = $em->find(Order::class, 42);
var_dump($a === $b);   // true : même instance, servie par l'identity map
```

**Impact sur les tests.** C'est le piège principal des tests de persistance : après un `flush()`, relire l'entité avec `find()` renvoie **l'objet déjà en mémoire**, pas ce qui est en base. Le test passe même si l'écriture est incorrecte. Il faut vider l'EntityManager (`clear()`) avant de relire (section 4).

### 2.4 États d'une entité

| État         | Signification                                                       | Comment on y arrive                                                                 |
| ------------ | ------------------------------------------------------------------- | ----------------------------------------------------------------------------------- |
| **NEW**      | Objet PHP inconnu de Doctrine                                       | `new Order()`                                                                       |
| **MANAGED**  | Suivi par l'UnitOfWork ; ses changements seront écrits au `flush()` | `persist()` sur NEW ; entité chargée depuis la base                                 |
| **REMOVED**  | Suivi, mais sera supprimé au `flush()`                              | `remove()` sur MANAGED                                                              |
| **DETACHED** | Correspond à une ligne en base, mais n'est plus suivi               | `clear()`, `detach()`, sérialisation, fermeture de l'EntityManager après une erreur |

**Impact sur les tests.** Modifier une entité DETACHED n'a aucun effet en base, sans erreur. Un test qui modifie une entité après un `clear()` puis appelle `flush()` ne vérifie rien.

### 2.5 Détection des changements

**Explication.** Avec la politique par défaut (_deferred implicit_), Doctrine garde une copie des valeurs chargées et compare propriété par propriété au `flush()`. Il n'est donc **pas nécessaire** d'appeler `persist()` sur une entité déjà MANAGED pour enregistrer une modification.

Points importants :

- La comparaison des objets (par exemple `DateTime`) se fait **par référence**. Modifier un `DateTime` existant (`$date->modify('+1 day')`) n'est pas détecté ; il faut affecter un nouvel objet. Les types `*_immutable` évitent ce piège.
- Avec la politique `DEFERRED_EXPLICIT` (attribut `#[ORM\ChangeTrackingPolicy('DEFERRED_EXPLICIT')]`), seules les entités passées à `persist()` sont examinées.

**Impact sur les tests.** Un test de persistance doit vérifier le résultat en base après rechargement : c'est le seul moyen de détecter un changement non pris en compte.

### 2.6 Le `flush()`

**Explication.** `flush()` calcule tous les changements de toutes les entités MANAGED, ouvre une transaction (sauf si une transaction est déjà ouverte), exécute les requêtes, puis valide. Si une requête échoue, la transaction est annulée et **l'EntityManager est fermé** : il devient inutilisable (`$em->isOpen() === false`) et ses entités sont détachées.

**Impact sur les tests.**

- Les contraintes de la base (unicité, clés étrangères, `NOT NULL`) ne sont vérifiées qu'au `flush()`, par la base. Aucun mock ne les reproduit.
- Après un test qui provoque volontairement une erreur SQL, l'EntityManager est fermé. Dans une application Symfony, `ManagerRegistry::resetManager()` fournit un nouvel EntityManager.

### 2.7 Lazy loading et proxies

**Explication.** Une relation `ManyToOne` ou `OneToOne` est chargée par défaut sous forme de **proxy** : un objet de la bonne classe dont les données ne sont lues en base qu'au premier accès. Les collections (`OneToMany`, `ManyToMany`) sont chargées au premier parcours. Le mécanisme technique des proxies varie selon les versions (classes générées, objets « lazy ghost », objets paresseux natifs de PHP 8.4 dans les versions récentes) ; le comportement observable reste le même.

**Impact sur les tests.**

- Un test qui affiche une liste et accède à une relation pour chaque élément déclenche une requête par élément : le problème **N+1**. Il ne se voit qu'avec une vraie base (compter les requêtes, ou utiliser une jointure `addSelect`).
- Une entité dont la relation n'a jamais été chargée peut lever une erreur si l'EntityManager a été fermé ou vidé.

### 2.8 Collections Doctrine

**Explication.** Les relations « vers plusieurs » utilisent `Doctrine\Common\Collections\Collection`. Dans le constructeur d'une entité, on initialise avec `ArrayCollection` ; une entité chargée depuis la base reçoit une `PersistentCollection` qui suit les ajouts et suppressions.

```php
use Doctrine\Common\Collections\ArrayCollection;
use Doctrine\Common\Collections\Collection;

#[ORM\OneToMany(targetEntity: OrderLine::class, mappedBy: 'order', cascade: ['persist'], orphanRemoval: true)]
private Collection $lines;

public function __construct()
{
    $this->lines = new ArrayCollection();
}
```

**Impact sur les tests.** En test unitaire, une entité construite avec `new` utilise une `ArrayCollection` : la logique de l'entité se teste sans Doctrine. Les comportements propres à `PersistentCollection` (chargement paresseux, `orphanRemoval`, `EXTRA_LAZY`) exigent un test d'intégration.

**Erreurs fréquentes.**

- Ne pas initialiser la collection dans le constructeur : erreur dès le premier `add()` en test unitaire.
- Exposer la collection modifiable (`getLines(): Collection`) et laisser le code appelant faire `->add()` sans passer par la méthode de l'entité qui synchronise les deux côtés (section 3.6).

---

## 3. Entités et mapping

### 3.1 Rôle d'une entité

**Explication.** Une entité est un objet métier avec une identité, persisté par Doctrine. Elle peut — et souvent devrait — contenir des règles métier (invariants, transitions d'état, calculs).

**Impact sur les tests.** Les règles d'une entité se testent **sans Doctrine** : `new`, appels de méthodes, assertions. Le mapping (attributs) n'intervient pas.

### 3.2 Exemple d'entité complète

```php
namespace App\Entity;

use App\Repository\OrderRepository;
use Doctrine\Common\Collections\ArrayCollection;
use Doctrine\Common\Collections\Collection;
use Doctrine\DBAL\Types\Types;
use Doctrine\ORM\Mapping as ORM;

#[ORM\Entity(repositoryClass: OrderRepository::class)]
#[ORM\Table(name: 'customer_order')]
class Order
{
    #[ORM\Id]
    #[ORM\GeneratedValue]
    #[ORM\Column]
    private ?int $id = null;

    #[ORM\Column(length: 20)]
    private string $status = 'draft';

    #[ORM\Column(type: Types::DATETIME_IMMUTABLE)]
    private \DateTimeImmutable $createdAt;

    #[ORM\ManyToOne(inversedBy: 'orders')]
    #[ORM\JoinColumn(nullable: false)]
    private Customer $customer;

    /** @var Collection<int, OrderLine> */
    #[ORM\OneToMany(targetEntity: OrderLine::class, mappedBy: 'order', cascade: ['persist'], orphanRemoval: true)]
    private Collection $lines;

    public function __construct(Customer $customer, \DateTimeImmutable $createdAt)
    {
        $this->customer = $customer;
        $this->createdAt = $createdAt;
        $this->lines = new ArrayCollection();
    }

    public function addLine(OrderLine $line): void
    {
        if ($this->status !== 'draft') {
            throw new \DomainException('Une commande validée ne peut plus être modifiée.');
        }
        if (!$this->lines->contains($line)) {
            $this->lines->add($line);
            $line->setOrder($this);          // synchronise le côté propriétaire
        }
    }

    public function removeLine(OrderLine $line): void
    {
        if ($this->lines->removeElement($line)) {
            // Synchronise le côté propriétaire pour que l'objet en mémoire reste cohérent.
            if ($line->getOrder() === $this) {
                $line->setOrder(null);
            }
            // Avec orphanRemoval, la ligne retirée de la collection est supprimée (DELETE) au flush :
            // la clé étrangère à null n'est jamais écrite, ce qui reste compatible avec JoinColumn(nullable: false).
        }
    }

    public function confirm(): void
    {
        if ($this->lines->isEmpty()) {
            throw new \DomainException('Impossible de valider une commande vide.');
        }
        $this->status = 'confirmed';
    }

    public function totalInCents(): int
    {
        $total = 0;
        foreach ($this->lines as $line) {
            $total += $line->subtotalInCents();
        }

        return $total;
    }

    public function getId(): ?int { return $this->id; }
    public function getStatus(): string { return $this->status; }
    /** @return Collection<int, OrderLine> */
    public function getLines(): Collection { return $this->lines; }
}
```

```php
#[ORM\Entity]
class OrderLine
{
    #[ORM\Id, ORM\GeneratedValue, ORM\Column]
    private ?int $id = null;

    #[ORM\ManyToOne(inversedBy: 'lines')]
    #[ORM\JoinColumn(nullable: false)]
    private ?Order $order = null;

    public function __construct(
        #[ORM\Column(length: 255)] private string $label,
        #[ORM\Column] private int $unitPriceInCents,
        #[ORM\Column] private int $quantity,
    ) {}

    public function setOrder(?Order $order): void { $this->order = $order; }
    public function getOrder(): ?Order { return $this->order; }
    public function subtotalInCents(): int { return $this->unitPriceInCents * $this->quantity; }
}
```

Les règles (statut `draft`, commande vide interdite) sont celles écrites dans ce code d'exemple. Dans un vrai projet, seules les règles présentes dans le code ou confirmées par l'utilisateur doivent être testées.

### 3.3 Identifiants et génération

| Stratégie                                                     | Fonctionnement                                                                                                                           | Conséquence pour les tests               |
| ------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------- |
| `#[ORM\GeneratedValue]` (AUTO par défaut)                     | Doctrine choisit selon la plateforme (auto-incrément ou séquence). Le choix exact selon la plateforme a évolué entre versions : vérifier | `getId()` vaut `null` avant le `flush()` |
| `IDENTITY`                                                    | Auto-incrément de la base                                                                                                                | Idem                                     |
| `SEQUENCE`                                                    | Séquence (PostgreSQL, Oracle)                                                                                                            | Idem                                     |
| Aucune génération (UUID ou ULID affecté dans le constructeur) | L'identifiant existe dès `new`                                                                                                           | Testable en unitaire sans base           |

**Erreurs fréquentes.**

- Tester une logique qui dépend de `getId()` en test unitaire avec un identifiant auto-généré : il vaut `null`. Ne pas forcer l'identifiant par réflexion ; si la logique dépend vraiment de l'identifiant, c'est un indice que le test relève de l'intégration, ou un point à signaler.
- Supposer des identifiants précis (`find(1)`) en test d'intégration : ils dépendent de l'ordre d'insertion et des séquences. Conserver l'objet créé et utiliser son identifiant.

### 3.4 Champs et types

Le type Doctrine fait la conversion entre la valeur PHP et la colonne SQL. Constantes dans `Doctrine\DBAL\Types\Types` (`STRING`, `INTEGER`, `BOOLEAN`, `DECIMAL`, `DATETIME_IMMUTABLE`, `JSON`…). Dans les versions récentes, le type peut être déduit du type PHP de la propriété.

**Points à connaître.**

- `decimal` est renvoyé sous forme de **chaîne** en PHP, pour ne pas perdre de précision.
- `datetime` (mutable) vs `datetime_immutable` : voir 2.5.
- `json` : la comparaison pour détecter un changement porte sur la valeur entière.
- Fuseaux horaires : les types `datetime` standard ne stockent pas le fuseau.

**Impact sur les tests.** Les conversions (précision des décimaux, troncature des chaînes à `length`, fuseau) ne se vérifient qu'après un aller-retour réel en base.

### 3.5 Relations

| Relation     | Exemple                             | Côté propriétaire                                                                     |
| ------------ | ----------------------------------- | ------------------------------------------------------------------------------------- |
| `ManyToOne`  | Plusieurs `OrderLine` → une `Order` | **Toujours propriétaire** : il porte la clé étrangère                                 |
| `OneToMany`  | Une `Order` → plusieurs `OrderLine` | **Toujours inverse** (`mappedBy`) : le côté propriétaire est le `ManyToOne` d'en face |
| `OneToOne`   | `User` ↔ `Profile`                  | Le côté qui porte la **`JoinColumn`** (la clé étrangère est dans sa table)            |
| `ManyToMany` | `Article` ↔ `Tag`                   | Le côté qui porte la **`JoinTable`** (table de jointure)                              |

**`inversedBy` n'est pas à lui seul le critère universel.** Dans une relation **unidirectionnelle**, il n'y a ni `inversedBy` ni `mappedBy`, et le seul côté déclaré est propriétaire. Les attributs `#[ORM\JoinColumn]` et `#[ORM\JoinTable]` peuvent aussi être omis : Doctrine applique alors des valeurs par défaut, mais c'est toujours ce côté qui définit la colonne ou la table de jointure. Le critère fiable est donc : **le côté inverse est celui qui déclare `mappedBy` ; l'autre côté est propriétaire.** Pour `OneToOne` et `ManyToMany`, lire les deux classes pour savoir lequel porte `mappedBy`.

### 3.6 Côté propriétaire et côté inverse

**Explication.** Doctrine **n'écrit en base que ce qui est défini sur le côté propriétaire**. Modifier seulement le côté inverse (`mappedBy`) ne produit aucune requête.

```php
// Ne sera PAS enregistré : seul le côté inverse est modifié
$order->getLines()->add($line);

// Enregistré : le côté propriétaire (OrderLine::$order) est renseigné
$line->setOrder($order);
```

D'où les méthodes de synchronisation comme `addLine()` qui mettent à jour **les deux côtés** : l'objet en mémoire reste cohérent et la base reçoit la clé étrangère.

**Impact sur les tests.**

- Unitaire : vérifier que `addLine()` renseigne bien les deux côtés (`$line->getOrder() === $order`).
- Intégration : vérifier, après `flush()`, `clear()` et rechargement, que la relation est en base.

### 3.7 `cascade` et `orphanRemoval`

| Option                                   | Effet                                                                                                           |
| ---------------------------------------- | --------------------------------------------------------------------------------------------------------------- |
| `cascade: ['persist']`                   | Persister le parent persiste les enfants nouveaux qui lui sont rattachés                                        |
| `cascade: ['remove']`                    | Supprimer le parent supprime les enfants, **au niveau de Doctrine** (les entités sont chargées puis supprimées) |
| `orphanRemoval: true`                    | Un enfant retiré de la collection est supprimé au `flush()`                                                     |
| `onDelete: 'CASCADE'` (sur `JoinColumn`) | Suppression en cascade **au niveau de la base** (clé étrangère SQL), sans passer par Doctrine                   |

**Impact sur les tests.** Les cascades ne se testent qu'en intégration. Un mock ne cascade rien.

**Erreurs fréquentes.**

- Confondre `cascade: ['remove']` (Doctrine) et `onDelete: 'CASCADE'` (SQL) : ils n'ont pas les mêmes effets sur les événements Doctrine et les entités en mémoire.
- Sans `cascade: ['persist']`, persister le parent avec un enfant nouveau provoque une erreur au `flush()` (« a new entity was found through the relationship… »).

### 3.8 Tester une entité sans Doctrine

```php
use App\Entity\Customer;
use App\Entity\Order;
use App\Entity\OrderLine;
use PHPUnit\Framework\TestCase;

class OrderTest extends TestCase
{
    private function draftOrder(): Order
    {
        return new Order(new Customer('alice@example.com'), new \DateTimeImmutable('2025-01-15'));
    }

    public function testAddingALineLinksItToTheOrder(): void
    {
        $order = $this->draftOrder();
        $line = new OrderLine('Clavier', 4990, 2);

        $order->addLine($line);

        self::assertSame($order, $line->getOrder());
        self::assertCount(1, $order->getLines());
    }

    public function testTheTotalIsTheSumOfLineSubtotals(): void
    {
        $order = $this->draftOrder();
        $order->addLine(new OrderLine('Clavier', 4990, 2));
        $order->addLine(new OrderLine('Souris', 1990, 1));

        self::assertSame(11970, $order->totalInCents());
    }

    public function testAnEmptyOrderCannotBeConfirmed(): void
    {
        $this->expectException(\DomainException::class);
        $this->expectExceptionMessage('Impossible de valider une commande vide.');

        $this->draftOrder()->confirm();
    }

    public function testAConfirmedOrderRejectsNewLines(): void
    {
        $order = $this->draftOrder();
        $order->addLine(new OrderLine('Clavier', 4990, 1));
        $order->confirm();

        $this->expectException(\DomainException::class);

        $order->addLine(new OrderLine('Souris', 1990, 1));
    }
}
```

Aucune base, aucun noyau, aucune doublure : l'entité est un objet PHP ordinaire.

### 3.9 État mémoire et persistance réelle des relations

Un test unitaire vérifie l'**état des objets en mémoire**. Il ne dit rien de ce que le `flush()` acceptera ou écrira. Exemple : `removeLine()` (section 3.2) met `OrderLine::$order` à `null`. Le test unitaire peut le constater, mais il ne prouve pas que le `flush()` est possible : la colonne est `nullable: false`. Ici, c'est `orphanRemoval: true` qui transforme l'opération en `DELETE`. Sans lui, le `flush()` tenterait d'écrire `NULL` et échouerait (`NotNullConstraintViolationException`).

| Point                                                 | Ce qu'un test unitaire prouve                                     | Ce qui exige un test d'intégration                                                                                                 |
| ----------------------------------------------------- | ----------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------- |
| Côté propriétaire / inverse (3.5, 3.6)                | Les deux côtés sont synchronisés en mémoire                       | La clé étrangère est écrite, relue après `clear()`                                                                                 |
| Relation non nullable (`JoinColumn(nullable: false)`) | Le setter accepte ou refuse `null`                                | Le `flush()` réussit ou échoue réellement, selon `orphanRemoval`, `cascade` et l'ordre des opérations                              |
| Suppression d'une entité référencée                   | Rien                                                              | `ForeignKeyConstraintViolationException`, `onDelete: 'CASCADE'` (SQL) ou `cascade: ['remove']` (Doctrine), entités liées restantes |
| `orphanRemoval`                                       | L'élément est retiré de la collection                             | Le `DELETE` a lieu au `flush()` ; l'enfant a disparu de la base                                                                    |
| Synchronisation des deux côtés                        | Les méthodes `add*()` / `remove*()` mettent à jour les deux côtés | Après rechargement, les deux côtés sont cohérents en base                                                                          |

**Règle.** Dès qu'un comportement dépend du mapping d'une relation (nullable, cascade, orphelins, suppression), le test unitaire ne suffit pas : ajouter un test d'intégration qui fait `flush()`, `clear()`, relit, et vérifie aussi le cas d'échec attendu (contrainte violée). Ne pas présenter une vérification en mémoire comme une preuve de persistance.

**Points de vigilance.**

- Clés étrangères inactives : SQLite ne les applique que si elles sont activées pour la connexion (section 9.2). Un test de suppression qui « passe » sur SQLite peut échouer en production.
- Retirer un enfant sans `orphanRemoval` et sans le supprimer explicitement laisse une ligne orpheline, ou fait échouer le `flush()` si la clé est non nullable : comportement à signaler, pas à figer.
- Une suppression en cascade côté Doctrine déclenche les événements de cycle de vie des enfants ; `onDelete: 'CASCADE'` côté SQL ne les déclenche pas.

---

## 4. EntityManager et cycle de persistance

### 4.1 Les opérations

| Méthode                    | Effet                                                                     | État avant → après                                                 | Requête SQL ?                         |
| -------------------------- | ------------------------------------------------------------------------- | ------------------------------------------------------------------ | ------------------------------------- |
| `persist($e)`              | Demande à Doctrine de suivre une entité nouvelle                          | NEW → MANAGED                                                      | **Non** (au `flush()`)                |
| `flush()`                  | Écrit tous les changements en attente, dans une transaction               | MANAGED/REMOVED → écrit en base ; REMOVED → NEW (n'est plus suivi) | **Oui**                               |
| `remove($e)`               | Programme la suppression                                                  | MANAGED → REMOVED                                                  | Non (au `flush()`)                    |
| `find(Class, $id)`         | Charge par identifiant ; utilise l'identity map                           | → MANAGED (ou `null`)                                              | Seulement si absent de l'identity map |
| `getReference(Class, $id)` | Renvoie un proxy sans requête, utile pour renseigner une relation         | → MANAGED (proxy)                                                  | Non (au premier accès à une donnée)   |
| `clear()`                  | Vide l'identity map ; toutes les entités sont détachées                   | MANAGED → DETACHED                                                 | Non                                   |
| `detach($e)`               | Détache une entité (et ses relations en `cascade: ['detach']`)            | MANAGED → DETACHED                                                 | Non                                   |
| `refresh($e)`              | Recharge l'état depuis la base, en écrasant les modifications non écrites | MANAGED → MANAGED                                                  | **Oui**                               |
| `contains($e)`             | Indique si l'entité est MANAGED dans cet EntityManager                    | —                                                                  | Non                                   |

### 4.2 `persist()` n'est pas `flush()`

**Explication.** `persist()` ne fait **aucune** requête. Il inscrit l'entité dans l'UnitOfWork. Rien n'existe en base tant que `flush()` n'a pas réussi. À l'inverse, une entité déjà MANAGED n'a pas besoin de `persist()` pour que ses modifications soient écrites.

```php
$order = new Order($customer, $now);
$em->persist($order);        // NEW → MANAGED, aucune requête, $order->getId() === null (identifiant auto-généré)
$em->flush();                // INSERT exécuté, identifiant renseigné

$order->confirm();           // entité MANAGED modifiée
$em->flush();                // UPDATE exécuté, sans nouveau persist()
```

### 4.3 Pourquoi vérifier `persist()` et `flush()` ne prouve pas l'enregistrement

```php
// Test unitaire tentant de « prouver » l'enregistrement
$em = $this->createMock(EntityManagerInterface::class);
$em->expects($this->once())->method('persist')->with($this->isInstanceOf(Order::class));
$em->expects($this->once())->method('flush');

$service->placeOrder($customer, $lines);
```

Ce test prouve seulement que deux méthodes ont été appelées. Il passerait aussi si :

- une colonne `NOT NULL` n'est pas renseignée (le vrai `flush()` échouerait) ;
- une contrainte d'unicité est violée ;
- le côté propriétaire d'une relation n'est pas renseigné (la relation ne serait pas enregistrée) ;
- il manque `cascade: ['persist']` (le vrai `flush()` lèverait une exception) ;
- un type ne convertit pas la valeur comme prévu.

**Quand ce mock reste acceptable.** Si le contrat du service est « enregistrer la commande », et que la persistance réelle est couverte par un test d'intégration ailleurs, un test unitaire peut vérifier que le service appelle bien la sauvegarde, en complément de ses autres règles. Il ne doit pas être présenté comme une preuve d'enregistrement.

### 4.4 Le test de persistance correct (intégration)

```php
use Doctrine\ORM\EntityManagerInterface;
use Symfony\Bundle\FrameworkBundle\Test\KernelTestCase;

class OrderPersistenceTest extends KernelTestCase
{
    private EntityManagerInterface $em;

    protected function setUp(): void
    {
        self::bootKernel();
        $this->em = static::getContainer()->get(EntityManagerInterface::class);
    }

    public function testAnOrderAndItsLinesAreStoredAndReloaded(): void
    {
        $customer = new Customer('alice@example.com');
        $order = new Order($customer, new \DateTimeImmutable('2025-01-15 10:00:00'));
        $order->addLine(new OrderLine('Clavier', 4990, 2));
        $this->em->persist($customer);
        $this->em->persist($order);           // la ligne suit grâce à cascade: ['persist']
        $this->em->flush();
        $id = $order->getId();

        $this->em->clear();                   // indispensable : sinon find() renvoie l'objet en mémoire

        $reloaded = $this->em->find(Order::class, $id);
        self::assertNotSame($order, $reloaded);
        self::assertCount(1, $reloaded->getLines());
        self::assertSame(9980, $reloaded->totalInCents());
        self::assertSame('draft', $reloaded->getStatus());
    }
}
```

L'isolation des données entre tests (transaction annulée, base réinitialisée) est traitée en section 8.

**Erreurs fréquentes.**

- Oublier `flush()` : rien n'est écrit, mais `find()` renvoie l'objet en mémoire et le test passe.
- Oublier `clear()` avant de relire : même problème.
- Utiliser `refresh()` sur une entité avec des relations non rafraîchies en cascade : seules les colonnes de l'entité sont rechargées. `clear()` + `find()` est plus sûr.

---

## 5. Repositories

### 5.1 Rôle

**Explication.** Un repository regroupe les requêtes d'un type d'entité. Il est le bon endroit pour le DQL et le QueryBuilder ; les services l'utilisent sans connaître les requêtes.

### 5.2 `ServiceEntityRepository`

Avec DoctrineBundle, un repository étend généralement `Doctrine\Bundle\DoctrineBundle\Repository\ServiceEntityRepository`, ce qui en fait un service injectable :

```php
namespace App\Repository;

use App\Entity\Order;
use Doctrine\Bundle\DoctrineBundle\Repository\ServiceEntityRepository;
use Doctrine\Persistence\ManagerRegistry;

/** @extends ServiceEntityRepository<Order> */
class OrderRepository extends ServiceEntityRepository
{
    public function __construct(ManagerRegistry $registry)
    {
        parent::__construct($registry, Order::class);
    }
}
```

### 5.3 Méthodes héritées

| Méthode                                                                   | Renvoie                                                                                                                                                |
| ------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `find($id)`                                                               | Entité ou `null`                                                                                                                                       |
| `findOneBy(['status' => 'draft'], ['createdAt' => 'DESC'])`               | Première entité trouvée ou `null` ; si plusieurs lignes correspondent, seule la première est renvoyée, sans erreur : préciser un tri si l'ordre compte |
| `findBy(['status' => 'draft'], ['createdAt' => 'DESC'], $limit, $offset)` | Tableau d'entités                                                                                                                                      |
| `findAll()`                                                               | Tableau de toutes les entités (à éviter sur une grande table)                                                                                          |
| `count(['status' => 'draft'])`                                            | Entier                                                                                                                                                 |

### 5.4 Méthode personnalisée

```php
/** @return list<Order> commandes validées d'un client, plus récentes d'abord */
public function findConfirmedForCustomer(Customer $customer, int $limit = 20): array
{
    return $this->createQueryBuilder('o')
        ->andWhere('o.customer = :customer')
        ->andWhere('o.status = :status')
        ->setParameter('customer', $customer)
        ->setParameter('status', 'confirmed')
        ->orderBy('o.createdAt', 'DESC')
        ->setMaxResults($limit)
        ->getQuery()
        ->getResult();
}
```

### 5.5 Paramètres et sécurité

**Toujours passer les valeurs par `setParameter()`**, jamais par concaténation : la valeur est envoyée séparément de la requête, ce qui empêche l'injection SQL.

```php
// Dangereux : injection possible
->andWhere("o.status = '" . $status . "'")

// Correct
->andWhere('o.status = :status')->setParameter('status', $status)

// Liste de valeurs : l'ORM détecte le tableau
->andWhere('o.status IN (:statuses)')->setParameter('statuses', ['draft', 'confirmed'])
```

Les noms de colonnes et le sens de tri ne peuvent pas être paramétrés : s'ils viennent de l'utilisateur, ils doivent être filtrés par une liste de valeurs autorisées dans le code.

### 5.6 Tester un service qui dépend d'un repository

**Service testé.**

```php
final class LoyaltyService
{
    public function __construct(private OrderRepository $orders) {}

    /** Client fidèle : au moins 5 commandes validées. */
    public function isLoyal(Customer $customer): bool
    {
        return \count($this->orders->findConfirmedForCustomer($customer, 5)) >= 5;
    }
}
```

**Test unitaire avec stub.**

```php
public function testACustomerWithFiveConfirmedOrdersIsLoyal(): void
{
    $customer = new Customer('alice@example.com');
    $orders = $this->createStub(OrderRepository::class);
    $orders->method('findConfirmedForCustomer')->willReturn(array_fill(0, 5, new Order($customer, new \DateTimeImmutable())));

    self::assertTrue((new LoyaltyService($orders))->isLoyal($customer));
}

public function testACustomerWithFourConfirmedOrdersIsNotLoyal(): void
{
    $customer = new Customer('alice@example.com');
    $orders = $this->createStub(OrderRepository::class);
    $orders->method('findConfirmedForCustomer')->willReturn(array_fill(0, 4, new Order($customer, new \DateTimeImmutable())));

    self::assertFalse((new LoyaltyService($orders))->isLoyal($customer));
}
```

Si le projet définit une interface de repository (`OrderRepositoryInterface`), doubler l'interface. Pour un repository appelé plusieurs fois dans un scénario, un _fake_ en mémoire est souvent plus lisible (Skill `phpunit`, section Fake).

**Ce que ces tests ne prouvent pas.** Que `findConfirmedForCustomer()` filtre vraiment sur le client et le statut, trie par date, et limite le nombre. Le stub renvoie ce qu'on lui dit. Ces points exigent un test d'intégration du repository (section 7).

---

## 6. QueryBuilder, DQL et SQL

### 6.1 Les quatre façons d'écrire une requête

|                                                                    | Langage                    | Travaille sur                            | Résultat                              | Portabilité            |
| ------------------------------------------------------------------ | -------------------------- | ---------------------------------------- | ------------------------------------- | ---------------------- |
| **DQL**                                                            | Chaîne proche du SQL       | **Entités et propriétés** (`o.customer`) | Entités, tableaux, scalaires          | Indépendant de la base |
| **ORM QueryBuilder**                                               | API PHP qui produit du DQL | Entités et propriétés                    | Comme DQL                             | Indépendant de la base |
| **SQL natif via l'ORM** (`createNativeQuery` + `ResultSetMapping`) | SQL du moteur              | Tables et colonnes                       | Entités ou scalaires selon le mapping | Dépend du moteur       |
| **DBAL QueryBuilder** / SQL DBAL                                   | SQL du moteur              | **Tables et colonnes**                   | Tableaux                              | Partiellement          |

### 6.2 Exemples

**WHERE et paramètres (DQL).**

```php
$orders = $em->createQuery(
    'SELECT o FROM App\Entity\Order o WHERE o.status = :status AND o.createdAt >= :since'
)
    ->setParameter('status', 'confirmed')
    ->setParameter('since', new \DateTimeImmutable('2025-01-01'))
    ->getResult();
```

**INNER JOIN, LEFT JOIN et chargement des relations (QueryBuilder).**

```php
// INNER JOIN : seulement les commandes qui ont au moins une ligne
// addSelect('l') charge les lignes dans la même requête (évite le N+1)
$qb = $this->createQueryBuilder('o')
    ->innerJoin('o.lines', 'l')
    ->addSelect('l')
    ->andWhere('o.status = :status')
    ->setParameter('status', 'confirmed');

// LEFT JOIN : tous les clients, même sans commande
$qb = $em->createQueryBuilder()
    ->select('c', 'o')
    ->from(Customer::class, 'c')
    ->leftJoin('c.orders', 'o');
```

**GROUP BY, HAVING, COUNT et SUM (résultat scalaire).**

```php
$rows = $em->createQueryBuilder()
    ->select('IDENTITY(o.customer) AS customerId', 'COUNT(o.id) AS orderCount', 'SUM(l.unitPriceInCents * l.quantity) AS revenue')
    ->from(Order::class, 'o')
    ->innerJoin('o.lines', 'l')
    ->andWhere('o.status = :status')
    ->setParameter('status', 'confirmed')
    ->groupBy('o.customer')
    ->having('COUNT(o.id) >= :min')
    ->setParameter('min', 5)
    ->orderBy('revenue', 'DESC')
    ->getQuery()
    ->getArrayResult();
// [['customerId' => 12, 'orderCount' => 7, 'revenue' => '154300'], ...] — types bruts renvoyés par le pilote
```

**Valeur unique.**

```php
$count = (int) $em->createQuery('SELECT COUNT(o.id) FROM App\Entity\Order o WHERE o.status = :s')
    ->setParameter('s', 'draft')
    ->getSingleScalarResult();
```

**ORDER BY, LIMIT et OFFSET.**

```php
$page = $this->createQueryBuilder('o')
    ->orderBy('o.createdAt', 'DESC')
    ->addOrderBy('o.id', 'DESC')      // départage les dates identiques : ordre stable
    ->setFirstResult(40)              // OFFSET
    ->setMaxResults(20)               // LIMIT
    ->getQuery()
    ->getResult();
```

Attention : `setMaxResults()` sur une requête qui charge une collection par jointure (`addSelect` sur un `OneToMany`) limite les **lignes SQL**, pas les entités racines. Utiliser alors le paginateur de l'ORM (`Doctrine\ORM\Tools\Pagination\Paginator`). Les versions 3.x les plus récentes le déprécient au profit d'un nouveau paginateur : vérifier lequel est disponible et non déprécié dans la version installée.

### 6.3 Modes d'hydratation

| Méthode                   | Résultat                                                                         |
| ------------------------- | -------------------------------------------------------------------------------- |
| `getResult()`             | Entités (ou tableaux mixtes si la requête sélectionne des scalaires)             |
| `getOneOrNullResult()`    | Une entité ou `null` ; exception si plusieurs résultats                          |
| `getSingleResult()`       | Exactement un résultat ; `NoResultException` ou `NonUniqueResultException` sinon |
| `getArrayResult()`        | Tableaux imbriqués, sans entités ni suivi                                        |
| `getScalarResult()`       | Tableau plat de valeurs                                                          |
| `getSingleScalarResult()` | Une seule valeur (`COUNT`, `SUM`…)                                               |
| `toIterable()`            | Itération ligne par ligne, pour les gros volumes                                 |

### 6.4 Pourquoi tester les requêtes avec une vraie base

Une requête peut être fausse de nombreuses façons qu'aucun mock ne détecte :

- erreur de syntaxe DQL ou nom de propriété erroné (détecté seulement à l'exécution) ;
- mauvais filtre (`OR` au lieu de `AND`, borne `>` au lieu de `>=`) ;
- jointure qui duplique ou élimine des lignes ;
- tri instable, pagination incorrecte ;
- comportement propre au moteur (sensibilité à la casse, tri des `NULL`, fonctions de date, types renvoyés par les agrégats).

Mocker `QueryBuilder` ou `Query` revient à réécrire la requête dans le test : il vérifie que le code appelle `andWhere()` avec une chaîne donnée, pas que le résultat est juste.

---

## 7. Stratégies de tests Doctrine

### 7.1 Test unitaire

**Ce qu'il teste.** La logique d'une entité, ou d'un service qui utilise un repository ou l'EntityManager.

**Comment.**

- `PHPUnit\Framework\TestCase`, sans noyau (Skill `symfony`, section 4).
- Repository : **stub** pour fournir des résultats, ou **fake** en mémoire.
- Entités et objets valeur : **réels**, construits avec `new` dans un état valide.
- EntityManager : seulement si l'appel de sauvegarde fait partie du contrat, et en sachant ce que cela ne prouve pas (section 4.3).

**Avantages.** Très rapide, précis, indépendant de la base, couvre facilement tous les cas limites de la logique.

**Limites.** Ne prouve rien sur les requêtes, le mapping, les contraintes, les cascades, les transactions ou le lazy loading.

### 7.2 Test d'intégration

**Ce qu'il teste.**

- Les méthodes de repository (DQL, QueryBuilder, SQL natif).
- Le mapping des entités (aller-retour en base).
- Les relations, côtés propriétaires, cascades et `orphanRemoval`.
- Les contraintes de la base (unicité, clés étrangères, `NOT NULL`).
- Les transactions et leur annulation.

**Comment.**

- `KernelTestCase`, `static::getContainer()` pour obtenir le repository ou l'EntityManager (Skill `symfony`, section 4.2).
- Une base dédiée à l'environnement `test`, avec le même moteur que la production si possible.
- Des données préparées **par chaque test** (section 8).
- Écrire, `flush()`, `clear()`, relire.

**Exemple : tester une méthode de repository.**

```php
class OrderRepositoryTest extends KernelTestCase
{
    private EntityManagerInterface $em;
    private OrderRepository $orders;

    protected function setUp(): void
    {
        self::bootKernel();
        $this->em = static::getContainer()->get(EntityManagerInterface::class);
        $this->orders = static::getContainer()->get(OrderRepository::class);
    }

    public function testItReturnsOnlyConfirmedOrdersOfTheCustomerNewestFirst(): void
    {
        $alice = new Customer('alice@example.com');
        $bob = new Customer('bob@example.com');
        $old = $this->confirmedOrder($alice, '2025-01-01');
        $recent = $this->confirmedOrder($alice, '2025-03-01');
        $this->draftOrder($alice, '2025-04-01');          // statut différent : exclu
        $this->confirmedOrder($bob, '2025-05-01');        // autre client : exclu
        $this->em->flush();
        $this->em->clear();

        $result = $this->orders->findConfirmedForCustomer($this->em->find(Customer::class, $alice->getId()));

        self::assertSame([$recent->getId(), $old->getId()], array_map(fn (Order $o) => $o->getId(), $result));
    }

    public function testItLimitsTheNumberOfResults(): void
    {
        $alice = new Customer('alice@example.com');
        for ($day = 1; $day <= 3; ++$day) {
            $this->confirmedOrder($alice, "2025-01-0$day");
        }
        $this->em->flush();
        $this->em->clear();

        $result = $this->orders->findConfirmedForCustomer($this->em->find(Customer::class, $alice->getId()), limit: 2);

        self::assertCount(2, $result);
    }

    // confirmedOrder() / draftOrder() : méthodes d'aide privées qui construisent et persistent les entités
}
```

Chaque test prépare les cas qui doivent être **exclus** autant que ceux qui doivent être inclus : c'est ce qui prouve le filtre.

**Avantages.** Prouve que la requête, le mapping et les contraintes fonctionnent réellement.

**Limites.** Plus lent ; exige une base de test disponible et isolée ; un échec peut venir de l'environnement. Si la base de test n'est pas le même moteur que la production, certains écarts restent invisibles.

### 7.3 Listeners Doctrine et UnitOfWork : deux niveaux complémentaires

Un listener ou subscriber Doctrine (`prePersist`, `preUpdate`, `onFlush`, `postFlush`…) contient une logique qui dépend de ce que Doctrine lui fournit. Deux tests se complètent.

**Exemple de code testé (hypothétique).**

```php
final class OrderTotalListener
{
    /** Recalcule le total des commandes modifiées pendant le flush. */
    public function onFlush(OnFlushEventArgs $args): void
    {
        $em = $args->getObjectManager();             // ORM 3 ; getEntityManager() en ORM 2.x (déprécié à partir de 2.13 environ : vérifier)
        $uow = $em->getUnitOfWork();

        foreach ($uow->getScheduledEntityUpdates() as $entity) {
            if (!$entity instanceof Order || !array_key_exists('status', $uow->getEntityChangeSet($entity))) {
                continue;
            }
            $entity->recalculateTotal();
            $uow->recomputeSingleEntityChangeSet($em->getClassMetadata(Order::class), $entity);
        }
    }
}
```

**Niveau 1 : test unitaire du listener.** L'UnitOfWork fait ici partie du contrat du listener : il est légitime de le doubler. `UnitOfWork` est une classe concrète non finale (vérifié en ORM 2.11.1, 3.6.9 et 3.8.0) : `createMock(UnitOfWork::class)` fonctionne. Vérifier :

- les entités traitées et celles ignorées (autre classe, champ non modifié) ;
- l'**entité transmise** à `recomputeSingleEntityChangeSet()` ou `computeChangeSet()` (`identicalTo()`), avec la bonne `ClassMetadata`. Sans cet appel, la modification faite dans `onFlush` n'est pas écrite : c'est une mutation à tuer ;
- l'absence d'appel quand rien ne doit changer (`never()`).

```php
public function testItRecomputesTheChangeSetOfAnOrderWhoseStatusChanged(): void
{
    $order = new Order(/* … */);
    $metadata = new ClassMetadata(Order::class);

    $uow = $this->createMock(UnitOfWork::class);
    $uow->method('getScheduledEntityUpdates')->willReturn([$order]);   // pas d'expects : lecture
    $uow->method('getEntityChangeSet')->willReturn(['status' => ['draft', 'confirmed']]);
    $uow->expects($this->once())
        ->method('recomputeSingleEntityChangeSet')
        ->with($this->identicalTo($metadata), $this->identicalTo($order));

    $em = $this->createStub(EntityManagerInterface::class);
    $em->method('getUnitOfWork')->willReturn($uow);
    $em->method('getClassMetadata')->willReturn($metadata);

    (new OrderTotalListener())->onFlush(new OnFlushEventArgs($em));

    self::assertSame(11970, $order->getTotalInCents());   // effet sur l'entité réelle
}
```

`createMock()` est obligatoire ici pour l'UnitOfWork, puisqu'un `expects()` est posé ; les méthodes seulement lues sont configurées sans `expects()` (Skill `phpunit`, section 6). Le constructeur de `OnFlushEventArgs` diffère entre ORM 2 et ORM 3 : le lire dans `vendor/doctrine/orm`.

**Niveau 2 : test d'intégration.** Un vrai EntityManager prouve ce que le test unitaire suppose :

- que le listener est **enregistré** (attribut `#[AsDoctrineListener]`, tag, configuration) et appelé ;
- que Doctrine **détecte réellement** le changement (changeset réel, champ mutable non détecté, section 2.5) ;
- que la modification faite dans le listener est **écrite** après `flush()` : `flush()`, `clear()`, relire, vérifier la valeur en base ;
- les effets sur les relations (entités créées dans `onFlush`, cascades).

**Choisir.**

| Question                                                                                        | Niveau            |
| ----------------------------------------------------------------------------------------------- | ----------------- |
| Quelles entités le listener traite-t-il, avec quelle règle, et que transmet-il à l'UnitOfWork ? | Unitaire          |
| Le listener est-il appelé, et son effet est-il réellement persisté ?                            | Intégration       |
| Le listener ne contient presque pas de logique (une affectation) ?                              | Intégration seule |
| La règle est complexe (plusieurs branches, plusieurs classes d'entités) ?                       | Les deux          |

Un test unitaire de listener ne doit jamais être présenté comme la preuve que la modification est enregistrée.

---

## 8. Préparation et isolation de la base de test

### 8.1 Base dédiée

**Ne jamais exécuter de tests sur une base de développement ou de production.** Un test d'intégration écrit, modifie et supprime des données ; certains outils vident des tables entières.

Avant tout test d'intégration, vérifier :

- `DATABASE_URL` dans `.env.test` / `.env.test.local` ;
- le `dbname_suffix` éventuel dans `when@test` de `doctrine.yaml` ;
- que la base de test existe et que son schéma est à jour.

Commandes courantes, **toujours avec `--env=test`** et après confirmation de l'utilisateur :

```bash
php bin/console doctrine:database:create --env=test
php bin/console doctrine:schema:create --env=test        # ou doctrine:migrations:migrate --env=test selon le projet
```

### 8.2 Outils courants (à utiliser seulement s'ils sont déjà installés)

| Outil                               | Rôle                                                                   | Point d'attention                                                                                              |
| ----------------------------------- | ---------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------- |
| `doctrine/doctrine-fixtures-bundle` | Classes de fixtures chargées par `doctrine:fixtures:load`              | Par défaut, la commande **vide la base** avant de charger : uniquement sur la base de test, après confirmation |
| `zenstruck/foundry`                 | Fabriques d'entités dans les tests ; traits pour réinitialiser la base | Suivre l'usage existant dans le projet (noms de traits et API selon la version)                                |
| `dama/doctrine-test-bundle`         | Chaque test s'exécute dans une transaction annulée à la fin            | S'active comme extension PHPUnit dans `phpunit.xml(.dist)` ; vérifier qu'elle y est déclarée                   |

**Ne jamais installer ni ajouter une dépendance sans l'accord de l'utilisateur.** Si aucun outil n'est présent, proposer une approche et demander.

### 8.3 Transactions et rollback entre tests

**Explication.** Ouvrir une transaction avant chaque test et l'annuler après remet la base dans son état initial, rapidement. C'est ce que fait DAMA DoctrineTestBundle. Sans lui, on peut le faire manuellement :

```php
protected function setUp(): void
{
    self::bootKernel();
    $this->em = static::getContainer()->get(EntityManagerInterface::class);
    $this->em->getConnection()->beginTransaction();
}

protected function tearDown(): void
{
    // setUp() peut avoir échoué avant l'initialisation de $this->em (noyau, connexion…)
    if (isset($this->em)) {
        $connection = $this->em->getConnection();
        if ($connection->isTransactionActive()) {
            $connection->rollBack();
        }
    }
    parent::tearDown();
}
```

**Limites.**

- Le code testé qui fait ses propres `commit()` interagit avec la transaction du test (transactions imbriquées / points de sauvegarde selon la configuration et la version de DBAL).
- Sur MySQL/MariaDB, les instructions DDL (`CREATE`, `ALTER`, `TRUNCATE`) valident implicitement la transaction.
- Si le test provoque une erreur SQL, l'EntityManager est fermé (section 2.6).

### 8.4 Nettoyage et réinitialisation

Alternatives à la transaction : purger les tables concernées avant chaque test, ou recréer le schéma. Plus lent, mais compatible avec le code qui valide ses propres transactions.

### 8.5 Données indépendantes pour chaque test

- Chaque test crée les données dont il a besoin, dans son _Arrange_.
- Pas de dépendance à des fixtures globales dont le contenu peut changer, sauf convention du projet.
- Pas d'identifiants en dur ; pas de dépendance à l'ordre des tests.
- Valeurs uniques (e-mails, références) quand une contrainte d'unicité existe et que la base n'est pas réinitialisée.

### 8.6 Pièges d'isolation propres à Doctrine

| Source de contamination                                                           | Symptôme                                                                                                            | Précaution                                                                                                                                                       |
| --------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **EntityManager** conservé entre tests (propriété statique, `setUpBeforeClass()`) | Entités d'un test visibles dans le suivant ; EM fermé par une erreur SQL précédente                                 | Obtenir l'EM dans `setUp()` après le démarrage du Kernel ; ne jamais le stocker en statique                                                                      |
| **Identity Map**                                                                  | `find()` renvoie l'objet en mémoire au lieu de la ligne en base ; une écriture ratée passe inaperçue                | `flush()`, puis `clear()` avant de relire (section 2.3)                                                                                                          |
| **UnitOfWork** après une exception                                                | EM fermé (`isOpen() === false`) : les tests suivants du même Kernel échouent en cascade                             | `ManagerRegistry::resetManager()` dans le test qui provoque l'erreur, ou redémarrage du Kernel                                                                   |
| **Transactions**                                                                  | Rollback de test incompatible avec le code qui valide lui-même, avec le DDL MySQL, ou avec des connexions multiples | Choisir rollback ou remise à zéro selon le code (sections 8.3 et 8.4) ; le signaler                                                                              |
| **Fixtures globales**                                                             | Un test dépend de données qu'un autre modifie ; l'ordre d'exécution change le résultat                              | Chaque test crée ses données ; fixtures communes en lecture seule seulement                                                                                      |
| **Remise à zéro de la base**                                                      | Schéma recréé sur la mauvaise base, ou suite lente                                                                  | Garde-fou qui refuse toute base non dédiée aux tests (nom, chemin, suffixe `_test`) avant toute suppression ; réinitialiser par transaction si le code le permet |
| **Kernel redémarré entre deux requêtes** du client de test                        | EM obtenu avant la requête différent de celui qui a écrit                                                           | Relire depuis `static::getContainer()` après la requête (Skill `symfony`, section 4.4)                                                                           |
| **Fichier SQLite partagé**                                                        | Exécutions parallèles ou successives qui se marchent dessus                                                         | Un fichier par processus si exécution parallèle ; supprimé ou recréé par le bootstrap des tests                                                                  |

**Différences ORM 2 et ORM 3 qui touchent l'isolation.** `clear(Entity::class)` (vidage partiel) n'est plus supporté en ORM 3 : utiliser `clear()` complet (section 1.2). `flush($entity)` ne cible plus une entité : un `flush()` dans un test écrit **toutes** les entités gérées, y compris celles préparées pour un autre scénario du même test. Les arguments des événements (`getEntityManager()` en ORM 2, `getObjectManager()` en ORM 3) diffèrent aussi : section 7.3.

**Vérifier l'isolation.** Lancer la suite d'intégration plusieurs fois, en ordre aléatoire et en ordre inverse (`--order-by=random`, `--order-by=reverse`) : un test qui ne passe que dans un certain ordre dépend d'un état laissé par un autre.

---

## 9. Transactions et gestion des erreurs

### 9.1 Transactions

**Explication.** Une transaction regroupe plusieurs écritures : soit toutes sont validées (`commit`), soit aucune (`rollBack`). `flush()` ouvre et valide déjà sa propre transaction ; une transaction explicite sert à regrouper plusieurs `flush()` ou des écritures DBAL.

**Démarcation explicite (ORM et DBAL, toutes versions).**

```php
$em->getConnection()->beginTransaction();
try {
    $order->confirm();
    $stock->reserve($order);
    $em->flush();
    $em->getConnection()->commit();
} catch (\Throwable $e) {
    $em->getConnection()->rollBack();
    throw $e;
}
```

**Avec une fonction de rappel — selon la version installée.**

| API                                                   | Disponibilité                                                                                                                                                                                                                   |
| ----------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `EntityManagerInterface::wrapInTransaction(callable)` | ORM 2.x récents et ORM 3.x. Exécute la fonction, `flush()` puis `commit()` ; en cas d'exception, `rollBack()` et relance l'exception (l'EntityManager peut alors être fermé : vérifier le comportement de la version installée) |
| `EntityManagerInterface::transactional(callable)`     | ORM 2.x (déprécié dans les dernières 2.x) ; **supprimé en ORM 3**                                                                                                                                                               |
| `Doctrine\DBAL\Connection::transactional(callable)`   | DBAL 3.x et 4.x. `commit()` ou `rollBack()` automatique, sans `flush()` de l'ORM                                                                                                                                                |

```php
// ORM, si wrapInTransaction() existe dans la version installée
$em->wrapInTransaction(function (EntityManagerInterface $em) use ($order, $stock): void {
    $order->confirm();
    $stock->reserve($order);
});
```

### 9.2 Exceptions et contraintes d'intégrité

Les erreurs de la base sont converties par DBAL en exceptions typées (namespace `Doctrine\DBAL\Exception\`), par exemple :

| Exception                                | Cause                                                                              |
| ---------------------------------------- | ---------------------------------------------------------------------------------- |
| `UniqueConstraintViolationException`     | Doublon sur une colonne ou un index unique                                         |
| `ForeignKeyConstraintViolationException` | Référence vers une ligne inexistante, ou suppression d'une ligne encore référencée |
| `NotNullConstraintViolationException`    | Colonne obligatoire non renseignée                                                 |

Avec l'ORM, ces exceptions surviennent au `flush()`, et l'EntityManager est ensuite fermé.

**Conséquence pour le code testé.** Un service qui intercepte `UniqueConstraintViolationException` pour la transformer en erreur métier se teste de deux façons :

- **Unitaire** : un stub de la dépendance lève l'exception, on vérifie la transformation. Construire une vraie exception DBAL demande des objets internes au pilote ; si c'est trop complexe, préférer l'intégration.
- **Intégration** : provoquer le vrai doublon en base et vérifier l'erreur métier. C'est la seule preuve que la contrainte existe réellement dans le schéma.

**Les contraintes de clés étrangères ne sont pas toujours actives** : SQLite ne les applique que si elles sont activées pour la connexion, et une table MySQL sous MyISAM les ignore. Un test qui « vérifie » une violation de clé étrangère sur une base qui ne les applique pas passera à tort ou échouera sans raison claire.

### 9.3 Tester une transaction et son rollback (intégration)

```php
public function testNothingIsSavedWhenTheStockReservationFails(): void
{
    $customer = new Customer('alice@example.com');
    $order = new Order($customer, new \DateTimeImmutable('2025-01-15'));
    $order->addLine(new OrderLine('Article épuisé', 1000, 1));
    $this->em->persist($customer);
    $this->em->persist($order);
    $this->em->flush();
    $orderId = $order->getId();

    $service = static::getContainer()->get(OrderConfirmationService::class);

    try {
        $service->confirm($orderId);
        self::fail('Une OutOfStockException était attendue.');
    } catch (OutOfStockException) {
        // attendu
    }

    $em = static::getContainer()->get('doctrine')->resetManager();  // l'EntityManager a pu être fermé par le rollback
    $reloaded = $em->find(Order::class, $orderId);
    self::assertSame('draft', $reloaded->getStatus());              // la confirmation a été annulée
}
```

Ce test suppose que le service ouvre lui-même la transaction. Si l'outillage du projet enveloppe déjà chaque test dans une transaction (section 8.3), vérifier le comportement des transactions imbriquées dans la version de DBAL installée.

### 9.4 Concurrence et verrouillage

**Verrouillage optimiste.** Une colonne de version est incrémentée à chaque écriture ; si une autre écriture a eu lieu entre la lecture et le `flush()`, Doctrine lève `Doctrine\ORM\OptimisticLockException`.

```php
#[ORM\Column(type: 'integer')]
#[ORM\Version]
private int $version = 1;
```

```php
use Doctrine\DBAL\LockMode;

$em->lock($order, LockMode::OPTIMISTIC, $expectedVersion);   // OptimisticLockException si la version ne correspond pas
```

**Verrouillage pessimiste.** Le verrou est pris en base (`SELECT ... FOR UPDATE`). Il exige une transaction ouverte ; sinon Doctrine lève une exception.

```php
$em->getConnection()->beginTransaction();
$order = $em->find(Order::class, $id, LockMode::PESSIMISTIC_WRITE);
```

**Impact sur les tests.**

- Optimiste : testable en intégration en simulant deux lectures (deux EntityManagers, ou modification directe de la version en base via DBAL entre la lecture et l'écriture).
- Pessimiste : une vraie concurrence demande plusieurs connexions simultanées ; un test PHPUnit séquentiel ne la reproduit pas. Tester au minimum qu'une transaction est exigée, et signaler la limite.
- `LockMode` est une classe à constantes en DBAL 3 et un enum en DBAL 4 : l'écriture `LockMode::OPTIMISTIC` est la même, mais le type attendu par les signatures diffère.

---

## 10. Migrations Doctrine

### 10.1 Rôle

**Explication.** Une migration est une classe PHP versionnée qui fait évoluer le schéma (et parfois les données) d'une version à la suivante. Doctrine Migrations enregistre dans une table les migrations déjà exécutées.

```php
namespace DoctrineMigrations;

use Doctrine\DBAL\Schema\Schema;
use Doctrine\Migrations\AbstractMigration;

final class Version20250115100000 extends AbstractMigration
{
    public function getDescription(): string
    {
        return 'Ajoute la colonne version à customer_order pour le verrouillage optimiste';
    }

    public function up(Schema $schema): void
    {
        $this->addSql('ALTER TABLE customer_order ADD version INT DEFAULT 1 NOT NULL');
    }

    public function down(Schema $schema): void
    {
        $this->addSql('ALTER TABLE customer_order DROP version');
    }
}
```

### 10.2 Générer et exécuter

| Commande                                                          | Effet                                                                                      |
| ----------------------------------------------------------------- | ------------------------------------------------------------------------------------------ |
| `doctrine:migrations:diff` (ou `make:migration` avec MakerBundle) | **Génère** une migration en comparant le mapping et le schéma réel. Ne modifie pas la base |
| `doctrine:migrations:migrate`                                     | **Exécute** les migrations en attente. Modifie la base                                     |
| `doctrine:migrations:status`                                      | Affiche les migrations exécutées et en attente                                             |
| `doctrine:migrations:execute <version> --down`                    | Exécute le `down()` d'une migration précise                                                |
| `doctrine:schema:validate`                                        | Vérifie la cohérence du mapping, et l'écart entre mapping et base                          |

`up()` applique le changement, `down()` l'annule. Un `down()` vide ou incomplet rend le retour arrière impossible.

### 10.3 Risques des migrations destructives

- `DROP COLUMN`, `DROP TABLE`, changement de type, ajout de `NOT NULL` sur une colonne contenant des `NULL` : perte de données ou échec en production alors que la base de test, vide, ne pose aucun problème.
- MySQL/MariaDB valident implicitement chaque instruction DDL : une migration qui échoue au milieu laisse le schéma à moitié modifié, même si elle est déclarée transactionnelle.
- Le `diff` génère parfois des changements non voulus (écart de configuration, différences de plateforme) : relire chaque migration générée.

### 10.4 Vérifier qu'une migration fonctionne

Sur une **base dédiée aux tests uniquement**, après confirmation :

1. Partir d'une base vide, exécuter toutes les migrations : `doctrine:migrations:migrate --env=test --no-interaction`.
2. Vérifier que le schéma correspond au mapping : `doctrine:schema:validate --env=test`.
3. Si le `down()` doit fonctionner : exécuter le `down()` puis le `up()` de la migration concernée.
4. Pour une migration de données : préparer des données représentatives **avant** la migration, l'exécuter, vérifier le résultat.

### 10.5 Logique métier ou schéma ?

| Vérification                                         | Nature                 | Outil                                                |
| ---------------------------------------------------- | ---------------------- | ---------------------------------------------------- |
| Règle d'une entité ou d'un service                   | Test unitaire          | `TestCase`                                           |
| Requête, mapping, contrainte                         | Test d'intégration     | `KernelTestCase` sur base de test migrée             |
| Migrations exécutables et cohérentes avec le mapping | Vérification de schéma | Commandes ci-dessus, souvent en intégration continue |

**Ne jamais exécuter une migration sur une base qui n'est pas dédiée aux tests.**

---

## 11. DBAL

### 11.1 ORM ou DBAL

|               | ORM                            | DBAL                                                           |
| ------------- | ------------------------------ | -------------------------------------------------------------- |
| Manipule      | Entités, relations             | Tables, lignes, colonnes                                       |
| Requêtes      | DQL, QueryBuilder ORM          | SQL, QueryBuilder DBAL                                         |
| Résultats     | Objets suivis par l'UnitOfWork | Tableaux                                                       |
| Usage typique | Modèle métier                  | Rapports, imports massifs, requêtes très spécifiques au moteur |

### 11.2 Connection et requêtes directes

```php
use Doctrine\DBAL\ArrayParameterType;
use Doctrine\DBAL\Connection;
use Doctrine\DBAL\ParameterType;

final class SalesReport
{
    public function __construct(private Connection $connection) {}

    /** @return list<array{customer_id: int|string, revenue: int|string}> */
    public function revenueByCustomer(\DateTimeImmutable $from, \DateTimeImmutable $to): array
    {
        return $this->connection->fetchAllAssociative(
            'SELECT o.customer_id, SUM(l.unit_price_in_cents * l.quantity) AS revenue
               FROM customer_order o
               JOIN order_line l ON l.order_id = o.id
              WHERE o.status = :status AND o.created_at >= :from AND o.created_at < :to
              GROUP BY o.customer_id
              ORDER BY revenue DESC',
            ['status' => 'confirmed', 'from' => $from, 'to' => $to],
            ['from' => 'datetime_immutable', 'to' => 'datetime_immutable'],
        );
    }

    public function archive(array $orderIds): int
    {
        return $this->connection->executeStatement(
            'UPDATE customer_order SET status = :status WHERE id IN (:ids)',
            ['status' => 'archived', 'ids' => $orderIds],
            ['status' => ParameterType::STRING, 'ids' => ArrayParameterType::INTEGER],   // ArrayParameterType : DBAL 3.6+
        );
    }
}
```

| Méthode                                      | Usage                                                               |
| -------------------------------------------- | ------------------------------------------------------------------- |
| `fetchAllAssociative($sql, $params, $types)` | Toutes les lignes, en tableaux associatifs                          |
| `fetchAssociative(...)`                      | Première ligne ou `false`                                           |
| `fetchOne(...)`                              | Première colonne de la première ligne ou `false`                    |
| `executeQuery(...)`                          | Renvoie un `Result` (`fetchAssociative()`, `iterateAssociative()`…) |
| `executeStatement(...)`                      | `INSERT`/`UPDATE`/`DELETE` ; renvoie le nombre de lignes affectées  |
| `insert()`, `update()`, `delete()`           | Raccourcis sur une table                                            |
| `createQueryBuilder()`                       | QueryBuilder DBAL                                                   |

**Types.** Le troisième argument indique comment convertir chaque paramètre (`ParameterType`, nom de type Doctrine comme `'datetime_immutable'`, `ArrayParameterType`). Les valeurs **renvoyées** ne sont pas converties : selon le pilote, un entier ou une somme peut arriver sous forme de chaîne.

**Transactions DBAL.** `beginTransaction()`, `commit()`, `rollBack()`, `transactional()` (section 9).

### 11.3 Différences de plateformes

| Point                  | Exemples de différences                                                                                |
| ---------------------- | ------------------------------------------------------------------------------------------------------ |
| Comparaison de chaînes | Sensible à la casse selon le moteur et la collation (MySQL souvent insensible, PostgreSQL sensible)    |
| Tri des `NULL`         | En premier ou en dernier selon le moteur                                                               |
| Fonctions              | Dates, concaténation, `LIMIT`/`OFFSET`, JSON : syntaxes différentes                                    |
| Types                  | Booléens, JSON, décimaux, dates avec fuseau : stockage et retour différents                            |
| Contraintes            | Clés étrangères désactivables (SQLite), moteurs de table (MySQL)                                       |
| Transactions           | DDL transactionnel en PostgreSQL, implicite en MySQL/MariaDB                                           |
| MySQL vs MariaDB       | Proches mais pas identiques (JSON, certaines fonctions) : `serverVersion` doit refléter le moteur réel |

**Une base SQLite en test ne garantit pas la compatibilité avec MySQL ou PostgreSQL.** Si la production utilise un autre moteur, signaler la limite et proposer de tester sur le même moteur.

### 11.4 Tester un composant DBAL

- **La requête SQL elle-même** (filtres, agrégats, tri) : test d'intégration avec une vraie connexion de test. C'est le seul test qui a du sens pour `SalesReport::revenueByCustomer()`.
- **La logique autour de la requête** (transformation des lignes, calculs, décisions) : si elle est importante, elle peut être isolée dans une méthode ou une classe testable unitairement à partir de tableaux. Si elle est dans la même méthode que la requête, le test d'intégration la couvre.
- **Mocker `Connection`** pour vérifier qu'une chaîne SQL donnée est envoyée : à éviter. Le test recopie le SQL et ne prouve pas qu'il fonctionne.

```php
public function testRevenueIsSummedPerCustomerForConfirmedOrdersInThePeriod(): void
{
    $connection = static::getContainer()->get(Connection::class);
    // Arrange : insérer clients, commandes (dans et hors période, confirmées et brouillons) et lignes,
    // via l'ORM ou $connection->insert(...)

    $rows = (new SalesReport($connection))->revenueByCustomer(
        new \DateTimeImmutable('2025-01-01'),
        new \DateTimeImmutable('2025-02-01'),
    );

    self::assertSame([[$aliceId, 9980], [$bobId, 1990]], array_map(
        static fn (array $r) => [(int) $r['customer_id'], (int) $r['revenue']],   // normalise les types du pilote
        $rows,
    ));
}
```

---

## 12. Erreurs fréquentes et anti-patterns

| Anti-pattern                                                                             | Pourquoi c'est un problème                                                                   | Que faire                                                                                          |
| ---------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------- |
| Mocker `EntityManagerInterface` pour « tester » une requête                              | Aucun SQL n'est exécuté ; le test vérifie des appels, pas un résultat                        | Test d'intégration du repository                                                                   |
| Mocker `QueryBuilder` et `Query`                                                         | Le test recopie la construction de la requête et casse au refactoring                        | Test d'intégration avec données incluses et exclues                                                |
| Vérifier seulement `persist()` et `flush()`                                              | Ne prouve ni contraintes, ni cascades, ni relations, ni types (section 4.3)                  | Test d'intégration : écrire, `flush()`, `clear()`, relire                                          |
| Utiliser une vraie base dans un test dit unitaire                                        | Lent, dépendant de l'environnement, mal classé                                               | `TestCase` + doublures, ou assumer un `KernelTestCase`                                             |
| Oublier `flush()` ou le rechargement                                                     | L'identity map renvoie l'objet en mémoire : le test passe à tort                             | `flush()`, `clear()`, puis `find()`                                                                |
| Ignorer côté propriétaire / inverse                                                      | La relation n'est pas écrite, sans erreur                                                    | Méthodes de synchronisation ; test unitaire des deux côtés + test d'intégration après rechargement |
| Négliger lazy loading et N+1                                                             | Performances dégradées invisibles en unitaire                                                | Jointures `addSelect` ; compter les requêtes en intégration si c'est un enjeu                      |
| Données partagées entre tests                                                            | Tests dépendants de l'ordre, échecs intermittents                                            | Chaque test crée ses données ; isolation (section 8)                                               |
| Mauvaise base                                                                            | Destruction de données de développement ou de production                                     | Vérifier `.env.test`, `dbname_suffix`, `--env=test`                                                |
| Confondre test du repository et test du service                                          | Le service est testé avec une vraie base sans raison, ou le repository « testé » par un stub | Service → stub/fake ; repository → base réelle                                                     |
| Identifiants en dur (`find(1)`)                                                          | Dépend de l'ordre d'insertion et des séquences                                               | Utiliser l'identifiant de l'objet créé                                                             |
| Tester sur SQLite et conclure pour PostgreSQL/MySQL                                      | Différences de plateforme masquées                                                           | Même moteur qu'en production, ou signaler la limite                                                |
| Modifier un `DateTime` mutable d'une entité                                              | Changement non détecté au `flush()`                                                          | Affecter un nouvel objet ; types immuables                                                         |
| Vérifier une relation mise à `null` en mémoire et conclure que la suppression fonctionne | Le `flush()` peut échouer (clé non nullable) ou laisser une ligne orpheline                  | Test d'intégration avec `flush()`, `clear()` et relecture (section 3.9)                            |
| Doubler l'UnitOfWork pour tester un service ordinaire                                    | Le test vérifie un détail interne au lieu du résultat                                        | Réserver ce doublage aux listeners qui utilisent l'UnitOfWork (section 7.3)                        |

---

## 13. Checklist de décision

À suivre avant de générer un test qui touche Doctrine :

1. **Quelle version de Doctrine ORM et DBAL est installée ?** Lire `composer.lock` ; consulter la section 1.2 pour les API concernées.
2. **La classe est-elle une entité, un repository ou un service ?** Lire le mapping, la classe parente, le rôle dans le code.
3. **Le comportement testé dépend-il réellement de Doctrine ?** Une règle de calcul dans une entité ou un service n'en dépend pas.
4. **Peut-on tester la logique avec un repository doublé ?** Si oui : `TestCase` + stub ou fake ; entités réelles.
5. **Faut-il vérifier une requête SQL, un mapping, une relation, une cascade, une contrainte ou une transaction ?** Si oui : test d'intégration.
6. **Existe-t-il déjà une infrastructure de tests d'intégration ?** Base de test, DAMA, Foundry, fixtures, classe de base commune. La réutiliser ; sinon, proposer une approche et demander avant d'ajouter quoi que ce soit.
7. **Quelle base est utilisée en production et en test ?** Si les moteurs diffèrent, signaler les limites (section 11.3).
8. **Les données de test sont-elles isolées ?** Chaque test crée ses données ; la base est remise à zéro entre les tests.
9. **Le test proposé vérifie-t-il réellement le comportement attendu ?** Rechargement après `clear()`, données exclues autant qu'incluses, valeurs exactes. Appliquer aussi la détection des tests fragiles de la Skill `phpunit`.

| Élément testé                                       | Stratégie recommandée                                                                                  |
| --------------------------------------------------- | ------------------------------------------------------------------------------------------------------ |
| Règle métier d'une entité                           | `TestCase`                                                                                             |
| Service utilisant un repository                     | `TestCase` + stub/fake                                                                                 |
| Repository personnalisé                             | `KernelTestCase` + vraie base                                                                          |
| QueryBuilder / DQL                                  | `KernelTestCase` + vraie base                                                                          |
| Relations et cascades                               | `KernelTestCase` + vraie base                                                                          |
| Relation non nullable, suppression, `orphanRemoval` | Unitaire pour la synchronisation en mémoire + `KernelTestCase` pour le `flush()` réel (section 3.9)    |
| Listener / subscriber Doctrine                      | Unitaire avec UnitOfWork doublé pour la logique + `KernelTestCase` pour l'effet persisté (section 7.3) |
| Persistance réelle                                  | `KernelTestCase` + vraie base                                                                          |
| Migration                                           | Test dédié sur base isolée                                                                             |
| Service utilisant DBAL                              | Unitaire ou intégration selon le comportement                                                          |
