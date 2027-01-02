---
title: "Migration"
weight: 210
group: "Upgrading"
outputs: [html, markdown]
---

## Migrating to 3.0

Most of the move to 3.0 is handled by an [OpenRewrite](https://docs.openrewrite.org/) recipe, `dev.morphia.UpgradeToMorphia30`,
shipped in the `dev.morphia.morphia:morphia-rewrite` artifact. Run it first, review the diff, and then work through the manual steps
in the rest of this page for whatever still doesn't compile. The 3.0 API also has a [class-by-class summary](../morphia-2.5-3.0-table/)
of what changed. If you're using a coding agent for the upgrade, point it at [Migrating with a Coding Agent](../migrating-with-agents/),
which walks it through the recipe, this page's manual steps, and the behavior changes to check.

{{< admonition type="note" title="Supported versions" >}}
2.5.x stays supported alongside 3.0.x, so you can move to 3.0 on your own schedule. 2.4.x and older are no longer supported; if
you're still on 2.4, [Migrating to 2.5](../../2.5/migrating/#migrating-to-25) covers that step. See
[Supported Versions](../issues-help/#supported-versions).
{{< /admonition >}}

### Running the upgrade recipe

Commit your work before running the recipe so you can review what it changed. With Maven, you can run it without editing your
pom:

```shell
mvn -U org.openrewrite.maven:rewrite-maven-plugin:run \
    -Drewrite.recipeArtifactCoordinates=dev.morphia.morphia:morphia-rewrite:3.0.0 \
    -Drewrite.activeRecipes=dev.morphia.UpgradeToMorphia30
```

Or add the plugin to your pom, with `morphia-rewrite` as a plugin dependency, and run `mvn rewrite:run`:

```xml
<plugin>
    <groupId>org.openrewrite.maven</groupId>
    <artifactId>rewrite-maven-plugin</artifactId>
    <version><!-- the current rewrite-maven-plugin release --></version>
    <configuration>
        <activeRecipes>
            <recipe>dev.morphia.UpgradeToMorphia30</recipe>
        </activeRecipes>
    </configuration>
    <dependencies>
        <dependency>
            <groupId>dev.morphia.morphia</groupId>
            <artifactId>morphia-rewrite</artifactId>
            <version>3.0.0</version>
        </dependency>
    </dependencies>
</plugin>
```

Use `mvn rewrite:dryRun` instead to write the changes to a patch file under `target/rewrite` without touching your sources. With
Gradle, apply the `org.openrewrite.rewrite` plugin, add `rewrite("dev.morphia.morphia:morphia-rewrite:3.0.0")` to your dependencies,
set `activeRecipe("dev.morphia.UpgradeToMorphia30")` in the `rewrite` block, and run `gradle rewriteRun`.

The recipe needs your code to compile against Morphia 2.5 so that it can see the types it's rewriting. Run it before you change the
Morphia version: with Maven, the recipe then updates the `morphia-core` dependency in your pom to 3.0 for you. Moving off 2.5's deprecated APIs first
leaves less for the recipe, and you, to handle.

In a Maven build, the recipe can only change Kotlin code that `rewrite-maven-plugin` can type. If your pom adds `src/main/kotlin`
with `build-helper-maven-plugin`, a common setup, the plugin parses those files without type information, and the recipe leaves
them unchanged while still reporting success. While you run the recipe, declare the Kotlin directories in `kotlin-maven-plugin`'s
own `<sourceDirs>` instead, or, in a project with no Java sources, set `<sourceDirectory>src/main/kotlin</sourceDirectory>`.

The recipe:

- rewrites aggregations, queries and updates to the 3.0 forms, described [below](#what-the-recipe-changes)
- converts `MapperOptions` to `MorphiaConfig` and `Morphia.createDatastore(client, "database")` to
  `createDatastore(client, MorphiaConfig.load().database("database"))` (see [MapperOptions removed](#mapperoptions-removed))
- migrates entity listeners to the per-event interfaces (see [Entity listeners](#entity-listeners))
- removes calls to `Datastore` methods that 3.0 no longer has, and moves types that changed packages

It can't restructure code that used the APIs 3.0 removes without a one-to-one replacement. Those are covered in the manual sections
that follow.

### What the recipe changes

#### Aggregations

Aggregations in 3.0 are built by passing stages to `pipeline(Stage...)` and run with `iterator()` or `toList()`. The recipe's
`PipelineRewriteRecipes` and `UnwrapFieldExpressions` groups make these changes:

| 2.5                                                                   | 3.0                                                                           |
|-----------------------------------------------------------------------|-------------------------------------------------------------------------------|
| A stage-named method, such as `aggregation.match(..)` or `group(..)` | The stage passed to `pipeline(..)`, such as `pipeline(match(..), group(..))` |
| `aggregation.out(Out.to("coll"))`                                     | `pipeline(Out.out("coll"))`                                                   |
| `aggregation.merge(Merge.into(..))`                                   | `pipeline(Merge.merge(..))`                                                   |
| `aggregation.execute(Target.class)`                                   | `datastore.aggregate(Source.class, Target.class)` ... `.iterator()`           |
| `aggregation.execute(Target.class, options)`                          | The options passed to `datastore.aggregate(..)`, then `.iterator()`           |
| `datastore.aggregate("collection")`                                   | `datastore.aggregate(Document.class, AggregationOptions.aggregationOptions().collection("collection"))` |
| `new AggregationOptions()`                                            | `AggregationOptions.aggregationOptions()`                                     |
| `Expressions.field("$qty")`, `Expressions.value(250)`                 | `"$qty"`, `250`: stages and expressions accept field names and values directly |
| `Expressions.of()`                                                    | `Expressions.document()`                                                      |

The 2.x stage factories that 3.0 removes are renamed to the factories named after each stage by `StageFactoryRename`, including
static imports of them. The arguments don't change:

| 2.5                                                                    | 3.0                                                                    |
|------------------------------------------------------------------------|------------------------------------------------------------------------|
| `AddFields.of()`, `AutoBucket.of()`, `Bucket.of()`, `Facet.of()`       | `addFields()`, `autoBucket()`, `bucket()`, `facet()`                   |
| `CollectionStats.with()`, `CurrentOp.of()`, `IndexStats.of()`, `PlanCacheStats.of()` | `collStats()`, `currentOp()`, `indexStats()`, `planCacheStats()` |
| `GeoNear.to(..)`, `GraphLookup.from(..)`, `Lookup.from(..)`            | `geoNear(..)`, `graphLookup(..)`, `lookup(..)`                         |
| `Group.of(..)`, `Projection.of()`, `Sort.on()`, `Unset.fields(..)`     | `group(..)`, `project()`, `sort()`, `unset(..)`                        |
| `Limit.of(n)`, `Skip.of(n)`, `Sample.of(n)`                            | `limit(n)`, `skip(n)`, `sample(n)`                                     |
| `Match.on(..)`, `Redact.on(..)`, `SortByCount.on(..)`, `Unwind.on(..)` | `match(..)`, `redact(..)`, `sortByCount(..)`, `unwind(..)`             |
| `ReplaceRoot.with(..)`, `ReplaceWith.with(..)`                         | `replaceRoot(..)`, `replaceWith(..)`                                   |
| `Merge.into(..)`, `Out.to(..)`                                         | `merge(..)`, `out(..)`                                                 |

A few expression helpers moved or were renamed too:

| 2.5                                                         | 3.0                                                                 |
|-------------------------------------------------------------|---------------------------------------------------------------------|
| `AccumulatorExpressions.stdDevPop(..)`, `stdDevSamp(..)`    | `WindowExpressions.stdDevPop(..)`, `stdDevSamp(..)`                 |
| `StringExpressions.substr(..)`                              | `StringExpressions.substrBytes(..)`, which is what `$substr` aliases |
| `BooleanExpressions.LogicalExpression`                      | `dev.morphia.aggregation.expressions.impls.LogicalExpression`       |
| `ObjectExpressions.MergeObjects`                            | `dev.morphia.aggregation.expressions.impls.MergeObjects`            |
| `dev.morphia.aggregation.codecs.ExpressionCodec`            | `dev.morphia.mapping.codec.expressions.ExpressionCodec`             |

For example:

```java
// 2.5
List<Document> list = datastore.aggregate(Sale.class)
    .match(eq("store", "downtown"))
    .sort(sort().ascending("item"))
    .execute(Document.class)
    .toList();

// 3.0
List<Document> list = datastore.aggregate(Sale.class, Document.class)
    .pipeline(
        match(eq("store", "downtown")),
        sort().ascending("item"))
    .iterator()
    .toList();
```

The recipe moves `execute(..)`'s target type and options to `datastore.aggregate(..)` only when `execute(..)` is in the same chain
as `datastore.aggregate(..)`, and the options are built there, such as `new AggregationOptions().allowDiskUse(true)`. Otherwise
it marks the call, renaming it to `iterator()` where it can: pass the target type and options to `datastore.aggregate(..)` where
the aggregation is created, and give the variable the target type. A variable that ran with different target types needs one
variable for each. In Java, an `execute(Book.class)` on an `Aggregation<Book>` variable needs no change, so the recipe only
renames it.

```java
// 2.5
Aggregation<Book> pipeline = datastore.aggregate(Book.class)
    .project(project().include("title"));
MorphiaCursor<ProjectedBook> books = pipeline.execute(ProjectedBook.class);

// 3.0
Aggregation<ProjectedBook> pipeline = datastore.aggregate(Book.class, ProjectedBook.class)
    .pipeline(project().include("title"));
MorphiaCursor<ProjectedBook> books = pipeline.iterator();
```

#### Queries and updates

| Recipe                | 2.5                                                         | 3.0                                                                         |
|-----------------------|-------------------------------------------------------------|-----------------------------------------------------------------------------|
| `RenameMethod`        | `datastore.createQuery(Type.class)`                         | `datastore.find(Type.class)`                                                |
| `QueryFindOptions`    | `datastore.find(Type.class)...first(options)`, or `iterator(options)` or `stream(options)` | `datastore.find(Type.class, options)...first()`, and so on |
| `ArraySliceMigration` | `new ArraySlice(limit)`, `new ArraySlice(skip, limit)`      | `ArraySlice.limit(limit)`, `ArraySlice.limit(limit).skip(skip)`             |
| `LogicalFilterAdd`    | `or().add(a).add(b)`, and the same for `and()` and `nor()`  | `or(a, b)`                                                                  |
| `RegexPatternMerge`   | `regex("field").pattern("p")`                               | `regex("field", "p")`                                                       |
| `UpdateExecute`       | `query.update(ops...).execute()`, `.execute(options)`       | `query.update(ops...)`, `query.update(options, ops...)`                     |
| `UpdateExecute`       | `query.modify(ops...).execute()`, `.execute(options)`       | `query.modify(ops...)`, `query.modify(options, ops...)`                     |
| `UpdateReturnType`    | `Update<T> update = query.update(..)`                       | `UpdateResult update = query.update(..)`                                    |
| `QueryExecute`        | `query.execute()`, `query.execute(options)`                 | `query.iterator()`, with the options moved by `QueryFindOptions`            |
| `MetaMigration`       | `new Meta(..)`, `Meta.textScore()`                          | `Meta.textScore(field)`, `Meta.indexKey(field)`, and the other `Meta` factories |
| `FindAndModifyOptionsMigration` | `new FindAndModifyOptions().returnNew(true)`      | `new ModifyOptions().returnDocument(ReturnDocument.AFTER)`                  |
| `RemoveMethodInvocations` | `new FindOptions().oplogReplay(true).batchSize(10)` | `new FindOptions().batchSize(10)`                                        |

`ArraySliceMigration` evaluates the limit before the skip, the reverse of the 2.5 constructor. It leaves `new ArraySlice(skip, limit)`
alone when that could change what the arguments evaluate to: when neither is a literal and either one has side effects, such as a
method call or, in Kotlin, a property read that could run a getter. That call doesn't compile in 3.0, so change it to `ArraySlice.limit(limit).skip(skip)` yourself. If the order the
arguments run in matters, assign them to local variables first.

In 3.0, `Query` no longer takes a `FindOptions` when you run it: pass the options to `Datastore.find(Class, FindOptions)` instead.
`QueryFindOptions` moves them, whether they're created inline or held in a variable, when the call is chained from that `find()`
call. If that `find()` already has a `FindOptions` that only names a collection, such as one written by `DatastoreFindCollection`
below, the recipe merges the two, but only when that collection is a string literal, a variable, or a field, and the moved options are created inline (`new FindOptions()...`). If the moved options name
a collection with a string literal, that collection wins, as it did in 2.x. If they name it any other way, the recipe can't tell
which collection 2.x would have used, so it leaves the call alone. The recipe leaves any other combination alone rather than drop or change either set
of options. For a query held in a variable, move the options yourself.

`FindOptions.oplogReplay(..)` is gone. The driver no longer has the flag, so 2.5 kept the value without ever sending it. The
recipe removes the call, which changes nothing your queries do. It removes the argument too, so if computing it does something
your code relies on, keep that part yourself. It leaves a call on a qualified field, such as `this.options.oplogReplay(true)`, or
on Kotlin's `this`, which then doesn't compile: delete those yourself.

`FindAndModifyOptions` becomes its parent type, `ModifyOptions`, and its one extra method, `returnNew(boolean)`, becomes the
matching `returnDocument(..)` call. In Kotlin, it converts `returnNew(..)` only when the argument is `true` or `false`. A variable or
computed flag is left as `returnNew(flag)`, which doesn't compile in 3.0, so change it to
`returnDocument(if (flag) ReturnDocument.AFTER else ReturnDocument.BEFORE)` yourself. `Meta.getField()` is renamed to `field()`, which is internal in 3.0.

`UpdateExecute` handles the `update(..).execute()` and `modify(..).execute()` chains, and `UpdateReturnType` changes variables
declared as `Update<T>` to `UpdateResult`, since `query.update(..)` now runs the update itself. Check any `Update` or `Modify` held
in a variable by hand: the update now runs where the variable is assigned, not where `execute()` was called. Code that uses the
legacy `UpdateOperations` API needs the manual changes described in [Legacy APIs](#legacy-query-update-and-aggregation-apis).

#### Removed `Datastore` overloads

| Recipe                       | 2.5                                                | 3.0                                                              |
|------------------------------|----------------------------------------------------|------------------------------------------------------------------|
| `DatastoreFindCollection`    | `datastore.find("collection", Type.class)`         | `datastore.find(Type.class, new FindOptions().collection("collection"))` |
| `DatastoreDeleteQuery`       | `datastore.delete(query)`, `delete(query, options)` | `query.delete()`, `query.delete(options)`                       |
| `DatastoreMergeWriteConcern` | `datastore.merge(entity, writeConcern)`            | `datastore.merge(entity, new InsertOneOptions().writeConcern(writeConcern))` |
| `DatastoreSaveInsertOptions` | `datastore.save(entity, new InsertOptions()...)`   | `datastore.save(entity, new InsertOneOptions()...)`              |
| `DatastoreSaveInsertOptions` | `datastore.save(collection, new InsertOptions()...)` | `datastore.save(new ArrayList<>(collection), new InsertManyOptions()...)` |
| `DatastoreSaveInsertOptions` | `datastore.save(collection)`, for a `Collection` that isn't a `List` | `datastore.save(new ArrayList<>(collection))`      |

In Kotlin, `DatastoreDeleteQuery` leaves a null-safe call such as `datastore?.delete(query)` unchanged.

In Kotlin, `DatastoreMergeWriteConcern` leaves a `merge(entity, writeConcern)` call unchanged when it is the whole body of an
expression-bodied function, such as `fun store(e: Entity) = datastore.merge(e, wc)`. In 3.0, `merge` returns the entity, so
rewriting it would change the function's inferred return type from `Unit`, or stop it compiling if `Unit` is declared. Change it to a
block body, `fun store(e: Entity) { datastore.merge(e, InsertOneOptions().writeConcern(wc)) }`, to keep the `Unit` return type.

`DatastoreSaveInsertOptions` only rewrites an `InsertOptions` that's created in the call, such as
`new InsertOptions().writeConcern(wc)`, because it has to rebuild it as the new type. When saving a single entity, it drops
`ordered(..)`, which `InsertOneOptions` doesn't have, as long as its argument has no side effects. The removed `Iterable` overloads
saved, and returned, a new copy of what they were given, so the recipe copies the argument too, even a `List`: into an `ArrayList`
in Java, which it can only do for a `Collection`, and with `toMutableList()` in Kotlin. It leaves the call alone if copying the
argument first would change the order in which option arguments with side effects run. Anything else is left for you to change as described in
[Keys, `AdvancedDatastore` and `InsertOptions`](#keys-advanceddatastore-and-insertoptions).

#### Removed `Datastore` methods

`enableDocumentValidation()`, `ensureCaps()` and `ensureIndexes()` were deprecated in 2.4 and are gone in 3.0. Morphia applies document
validation, capped collections and indexes itself when the datastore is created, for the entities it maps at that point, if the
matching setting is on. All three are off by default:

| 2.5 call                               | 3.0 setting                                                                       |
|----------------------------------------|-----------------------------------------------------------------------------------|
| `datastore.enableDocumentValidation()` | `morphia.apply-document-validations=true`, or `MorphiaConfig.applyDocumentValidations(true)` |
| `datastore.ensureCaps()`               | `morphia.apply-caps=true`, or `MorphiaConfig.applyCaps(true)`                     |
| `datastore.ensureIndexes()`            | `morphia.apply-indexes=true`, or `MorphiaConfig.applyIndexes(true)`               |

The recipe removes calls to all three. Removing the call doesn't turn the setting on, so if you relied on any of these, set it in your [configuration](../configuration/).

`getMapper()` and `getCodecRegistry()` were internal in 2.5 but declared on `Datastore`, as `toDocument()` was on `Query`, and 3.0
removes all three with no public replacement. The recipe marks each call: do what the code used them for with public API, or
report it. A common case is a loop that creates the indexes of each mapped entity, which the `morphia.apply-indexes` setting does
for you. It applies them all when the datastore is created, so an index that fails to build now stops the datastore from being
created, where a loop could catch the error and go on. To see the query Morphia sends in place of `toDocument()`, use `explain()`,
or run the query with `FindOptions.logQuery()` and then read `getLoggedQuery()`.

```java
// 2.5
DatastoreImpl datastore = (DatastoreImpl) Morphia.createDatastore(client, config);
for (EntityModel model : datastore.getMapper().getMappedEntities()) {
    datastore.ensureIndexes(model.getType());
}

// 3.0
Datastore datastore = Morphia.createDatastore(client, config.applyIndexes(true));
```

```kotlin
// 2.5
val datastore = Morphia.createDatastore(client, config) as DatastoreImpl
for (model in datastore.mapper.mappedEntities) {
    datastore.ensureIndexes(model.type)
}

// 3.0
val datastore = Morphia.createDatastore(client, config.applyIndexes(true))
```

`startSession()` and `startSession(ClientSessionOptions)` were deprecated in 2.4.22 and 2.5.4 and are gone in 3.0. Both left the
caller to commit or abort the transaction and close the session. The recipe doesn't change them, since moving a block into a lambda
can need changes it can't make safely, such as to local variables the block reassigns. Replace each use with one of:

- `withTransaction(..)`, when the session ran one transaction that you committed at the end. Morphia starts, commits and retries the
  transaction and closes the session.
- `withSession(..)`, when you manage transactions yourself or use the session without one. Morphia closes the session; anything inside
  the lambda stays yours to handle.

```java
// 2.5
try (MorphiaSession session = datastore.startSession()) {
    session.startTransaction();
    session.save(user);
    session.commitTransaction();
}

// 3.0
datastore.withTransaction(session -> session.save(user));
```

```kotlin
// 2.5
datastore.startSession().use { session ->
    session.startTransaction()
    session.save(user)
    session.commitTransaction()
}

// 3.0
datastore.withTransaction { session -> session.save(user) }
```

`withTransaction` retries the whole lambda when the server reports a transient transaction error, so keep side effects outside the
database, such as sending a message, out of it. See [Transactions](../transactions/).

#### Moved and renamed types

| 2.5                                          | 3.0                                       |
|----------------------------------------------|-------------------------------------------|
| `dev.morphia.utils.IndexDirection`           | `dev.morphia.mapping.IndexDirection`      |
| `dev.morphia.utils.IndexType`                | `dev.morphia.mapping.IndexType`           |
| `dev.morphia.mapping.MapperOptions.PropertyDiscovery` | `dev.morphia.mapping.PropertyDiscovery` |
| `dev.morphia.query.internal.MorphiaCursor`   | `dev.morphia.query.MorphiaCursor`         |
| `dev.morphia.EntityInterceptor`              | `dev.morphia.EntityListener`              |
| `dev.morphia.annotations.NotSaved`           | `dev.morphia.annotations.LoadOnly`        |

The recipe also removes `@dev.morphia.annotations.experimental.Constructor`, which 3.0 doesn't need.

#### `@Embedded` removed

`@Embedded` was deprecated in 2.2 and is gone in 3.0: use `@Entity` on every mapped type. A type that's only stored inside other
entities is an `@Entity` with no `@Id` field. The recipe makes this change for you:

- On a type with only `@Embedded`, it replaces `@Embedded` with `@Entity`, keeping any `useDiscriminator`, `discriminatorKey` and
  `discriminator` values. Both annotations have the same defaults for these, so the mapping doesn't change. `@Embedded`'s `value` was
  unused, so it's dropped. On `@Entity`, `value` names the collection.
- On a type with both annotations, it removes `@Embedded` and moves any of those three values that `@Entity` doesn't set over to
  `@Entity`. If both annotations set one of them to different values, `@Entity`'s value is kept and the recipe marks the annotation.
  Check the marked types, and keep whichever value your stored documents need.
- It removes `@Embedded` from anywhere else it appears.

Morphia can't map a type that has neither `@Entity` nor `@ExternalEntity`.

```java
// 2.5
@Embedded(useDiscriminator = false)
public class Address { ... }

// 3.0
@Entity(useDiscriminator = false)
public class Address { ... }
```

#### `MorphiaReference` removed

`MorphiaReference`, the experimental wrapper in `dev.morphia.mapping.experimental`, was deprecated in 2.3 and is gone in 3.0: use the
referenced type with `@Reference`. `MorphiaReference` stored the ids, as `@Reference(idOnly = true)` does, but a DBRef for an
entity of another type than the declared one, and loaded the entities on the first `get()`, as `@Reference(lazy = true)` does.
The recipe makes the change in Java:

- It changes a `MorphiaReference<T>` field to a `T` field annotated with `@Reference(idOnly = true, lazy = true)`, and a
  `MorphiaReference<T>` variable, parameter or return type to `T`. Where `T`, or the element type of a collection or map, is an
  interface or abstract class, which always holds other types, it leaves out `idOnly`, so 3.0 stores DBRefs. A lazy proxy
  subclasses `T`, so where `T` isn't a public, non-final class with a public or protected no-argument constructor, such as a
  package-private class or a record, it leaves out `lazy`, and the reference loads with the entity.
- It replaces `MorphiaReference.wrap(datastore, value)` with `value`, and `reference.get()` with `reference`. It drops a
  datastore argument that is a variable, a field or a getter such as `getDatastore()`, which it assumes does no other work.
- It marks what it can't change for you to finish by hand: a `MorphiaReference` used as a type argument, such as
  `List<MorphiaReference<T>>`; a variable, field or parameter of the raw type; a `MorphiaReference` of a collection other than a
  `List` or `Set`, which 3.0 loads as a single reference; a field that already has `@Reference`; calls to its other methods, such as
  `getIds()` and `isResolved()`, and method references such as `reference::get`; a `get()` or `wrap(..)` on its own as a
  statement, or a `get()` followed by a field read, which a lazy proxy doesn't load; and a `wrap(..)` whose datastore argument
  does other work, such as `connect()`, that removing it would skip.

In Kotlin it only marks each use: make the same changes by hand.

```java
// 2.5
@Entity
public class Book {
    private MorphiaReference<Author> author;

    public Author getAuthor() {
        return author.get();
    }

    public void setAuthor(Datastore datastore, Author author) {
        this.author = MorphiaReference.wrap(datastore, author);
    }
}

// 3.0
@Entity
public class Book {
    @Reference(idOnly = true, lazy = true)
    private Author author;

    public Author getAuthor() {
        return author;
    }

    public void setAuthor(Datastore datastore, Author author) {
        this.author = author;
    }
}
```

```kotlin
// 2.5
@Entity
class Book {
    var author: MorphiaReference<Author>? = null
}

// 3.0
@Entity
class Book {
    @Reference(idOnly = true, lazy = true)
    var author: Author? = null
}
```

Check two things on each migrated field. A lazy reference holds a proxy that loads its entities when one of the proxy's methods is
called; reading a field of the proxy directly doesn't load it, so go through a getter. A lazy collection or map answers `size()`
and `isEmpty()` from its ids, so where `references.get().size()` loaded the entities, and failed on a missing one,
`references.size()` doesn't. If you'd rather load the references with the entity, remove `lazy`, and note that an eager reference
fails to load the entity when a target is missing, unless you also set `ignoreMissing = true`.

And check what the field stores. `MorphiaReference` stored a DBRef rather than the id in two cases the recipe can't see: a single
reference to an entity of a subclass of its declared type, and an element of a collection or map whose entity is stored in another
collection than the declared type's. 3.0 reads DBRefs either way, but with `idOnly` it writes only ids, so a value from another
collection can't be found once it's saved again. If a field can hold such values, remove `idOnly`. See
[References](../references/).

### MapperOptions removed

`MapperOptions` and its `Builder` have been removed in 3.0.  The replacement is `MorphiaConfig`, which was introduced in 2.4 as the
preferred configuration API.  `MorphiaConfig` is immutable and supports both file-based configuration via
`META-INF/morphia-config.properties` and programmatic configuration.  See the [configuration section](../configuration/) for details.

`UpgradeToMorphia30` converts `MapperOptions` usages to `MorphiaConfig`. To run only that step, use the
`dev.morphia.rewrite.recipes.config.MorphiaConfigMigration` recipe from the same `morphia-rewrite` artifact.

### Entity listeners

`EntityListener` is now an empty marker interface. Each life cycle event has its own listener interface, and a listener implements the
ones for the events it handles. `hasAnnotation()` is gone: implementing an event's interface is what makes a listener handle it.

| 2.x `EntityListener` method                         | 3.0 interface                                                                     |
|-----------------------------------------------------|-----------------------------------------------------------------------------------|
| `prePersist(T entity, Document document, Datastore)` | `PrePersistListener<T>`: `prePersist(T entity, Datastore)`                       |
| `postPersist(T entity, Document document, Datastore)` | `PostPersistListener<T>`, or `PostPersistDocumentListener<T>` to keep the `Document` |
| `preLoad(T entity, Document document, Datastore)`    | `PreLoadListener<T>`: unchanged                                                  |
| `postLoad(T entity, Document document, Datastore)`   | `PostLoadListener<T>`, or `PostLoadDocumentListener<T>` to keep the `Document`     |

`Mapper.addInterceptor()` has been removed, along with `Mapper.getInterceptors()` and `Mapper.hasInterceptors()`. List global listeners in
the `morphia.listeners` setting, or pass them to `MorphiaConfig.listeners(...)`, instead. Listeners are now fixed when the datastore is
created. See [Life Cycle Methods](../life-cycle-methods/) for details.

The `dev.morphia.UpgradeToMorphia30` recipe migrates `EntityListener` and `EntityInterceptor` implementations to the new
interfaces, choosing `PostPersistDocumentListener` or `PostLoadDocumentListener` for a `postPersist` or `postLoad` that uses its
`Document`. It removes `hasAnnotation()` overrides and updates calls to the migrated methods. It marks what it can't migrate for
you to finish by hand:

- each `addInterceptor()` call
- each `getInterceptors()` and `hasInterceptors()` call: read the configured listeners from `MorphiaConfig.listeners()` instead
- a `prePersist` that uses its `Document`, which was always empty: to change what's saved, use a `PostPersistDocumentListener`
- a method that uses the old `Mapper` parameter: 3.0 has no public `Mapper`, so do what the method used it for with the `Datastore`,
  or report it
- an override that uses the `Document` when the method it overrides migrates without it
- an anonymous listener that handles more than one event, since it can implement only one interface
- calls it can't update, such as one that would drop a `Document` argument that does something, and calls to `hasAnnotation()`

Annotated life cycle methods, such as a `@PostLoad` method, are now allowed only on the entity itself. An `@EntityListeners` class
implements the event's interface instead, and Morphia rejects one that still has annotated methods when the entity is mapped. The
`UpgradeToMorphia30` recipe migrates these classes: it adds the interface for each event, removes the annotations, and has the
interface's method call the annotated methods, passing the entity, the `Document` and the `Datastore` they took. A method that already
has the interface's signature becomes the interface's method. It chooses the `Document` variant of an interface when a `postPersist`
or `postLoad` method takes the `Document`. It marks a class for you to finish by hand when:

- it extends a class that has annotated methods, or a class that is itself a listener
- a method would clash with one the class has or inherits, such as an inherited `postLoad`
- an annotated method throws a checked exception, takes a type the entity can't be passed as, or is generic in the entity
- a `@PrePersist` method uses its `Document`
- the class handles unrelated entity types, inherits `EntityListener` raw or with another type, or already uses the other interface
  for an event
- a type the new methods name, such as `Document` or `Datastore`, would be ambiguous in the file

The order of `@PreLoad` listeners has changed for entities created through a constructor, such as records. They now run after the
entity's properties are decoded, just before its `@PostLoad` listeners, because the instance can't exist any earlier.

### Final fields

JDK 26 restricts setting final fields through reflection ([JEP 500](https://openjdk.org/jeps/500)), and a future JDK will deny it
by default. Each final property of an entity, including one initialized where it's declared, should be a parameter of the constructor
Morphia uses. Otherwise Morphia logs a warning when it maps the entity and sets the property through reflection, and on a JVM that
denies setting final fields, such as one run with `--illegal-final-field-mutation=deny`, mapping fails. Add a constructor that takes
the final properties, or make them non-final. Entities with life cycle methods, or with `@EntityListeners` that handle their events,
are created through their no-argument constructor, so on such a JVM their properties must be non-final. With
`morphia.ignore-finals=true`, final properties are now skipped when loading as well as when saving, so a value stored before the
setting was turned on is no longer loaded. See [Final fields](../mapping/#final-fields).

### List inserts and saves

`insert(List)` and `save(List)` now report exactly which entities weren't stored. See [Saving Lists of Entities](../saving/).

- When any entity isn't stored they throw `MorphiaBulkWriteException`. It extends the driver's `MongoBulkWriteException`, so
  existing `catch` blocks still work, and adds `getFailures()`, `getFailedEntities()` and `getUnprocessedEntities()`.
- The indexes in `getWriteErrors()` now refer to positions in the list you passed. Before, they counted from the start of each
  entity class's own batch, so they were wrong for lists mixing classes.
- Entities going to the same collection are sent in one batch, rather than one batch per class.
- A `@Version` conflict inside `save(List)` now arrives as a `MorphiaBulkWriteException`, with the `VersionMismatchException` as
  its cause and in `getFailures()`, instead of as a bare `VersionMismatchException`. Code that catches `VersionMismatchException`
  around `save(List)` needs to catch `MorphiaBulkWriteException` instead. The same goes for a `MongoWriteException` from an entity
  that `save(List)` saves individually (one with an id or a version), such as a unique-index violation on a replace. Saving a single
  entity is unchanged.
- With `ordered(false)`, every batch and every individually saved entity is now attempted; before, the first failure stopped the
  rest.
- Entities that weren't stored have the version bump and any generated id rolled back, so they can be retried.

### Write concerns from `@Entity`

Writes made with default options now use the write concern an entity declares with `@Entity(concern = ...)`. In 2.x,
`InsertOneOptions`, `InsertManyOptions`, `ReplaceOptions`, `DeleteOptions` and `FindAndDeleteOptions` started out with
`WriteConcern.ACKNOWLEDGED`, and a write concern on the options always wins, so `insert`, `save`, `replace` and query deletes
ignored the entity's concern unless you passed `writeConcern(null)`. These options now start with no write concern. A write uses the
options' concern if you set one, then the entity's, then the collection's or database's default. The entity's concern also applies
when the options name an alternate collection.

Entities that declare a concern now get it on these writes. To keep the old behavior for a write, set it on the options, for example
`new InsertOneOptions().writeConcern(WriteConcern.ACKNOWLEDGED)`. When a list insert or save batches entities, those sharing a
collection but declaring different concerns now go out in separate batches.

`Query.update(UpdateOptions, UpdateOperator...)`, which `merge` also uses, now applies the write concern set on its `UpdateOptions`.
It used to ignore it. An unacknowledged `merge` returns the entity you passed in, since there's nothing to read back.

### Exceptions from `merge()`

`datastore.merge(entity)` now names the actual problem when it can't identify the stored document. In 2.x it threw a
`MappingException` reading "Could not get id for ..." in every case, even when the class wasn't mapped at all.

- If the entity's class isn't mapped, for example because `@Entity` is missing, it throws `NotMappableException`, as `save()`,
  `insert()` and `replace()` do.
- If the entity's id is `null`, or its class has no `@Id` property, it throws `MissingIdException`, as `replace()` does.

Both extend `RuntimeException`, not `MappingException`, so a `catch (MappingException e)` around `merge()` no longer catches them.
Catch `NotMappableException` or `MissingIdException` instead. The message of `MissingIdException` changed too, including when
`replace()` throws it: it now names the entity's class.

### Exceptions from `refresh()`

`datastore.refresh(entity)` now says why it can't reload an entity. In 2.x it threw a bare `java.util.NoSuchElementException` when the
entity's document was missing, and an entity with a `null` id was refreshed from a document with a `null` `_id` if one existed.

- If no document has the entity's id, for example because it was deleted or never saved, it throws `DocumentNotFoundException`, with
  the entity's class and id in the message.
- If the entity's id is `null`, it throws `MissingIdException`, as `merge()` and `replace()` do.

A `catch (NoSuchElementException e)` around `refresh()` no longer catches the missing document. Catch `DocumentNotFoundException`
instead. It extends `MappingException`.

### Untyped values and per-entity discriminator keys

An entity can store its discriminator under its own key with `@Entity(discriminatorKey = "...")`. Where nothing else says what type a
stored document is, Morphia 2.x looked only for the configured key (`morphia.discriminator-key`, `_t` by default). That covers values
held by a field of type `Object`, or in a `List<Object>` or a `Map<String, Object>`. An entity using its own key was read back from
those places as a `Document`. In 3.0 it's read back as the entity, once Morphia has mapped it, as it already was when it used the
configured key.

This can change what you read back. A stored document in one of those places that has a string field named like an entity's own
discriminator key, holding exactly that entity's discriminator, now loads as that entity rather than as a `Document`. For example, with
`@Entity(discriminatorKey = "type", discriminator = "PNG") class Png`, the untyped value `{type: "PNG", ...}` loads as a `Png`. A field of
that name holding anything else, such as another value, a number, or a different entity's discriminator, still leaves the document a
`Document`, as before.

If you keep plain documents in untyped fields and their field names overlap an entity's discriminator key, check that their values can't
match that entity's discriminator, or give the field a type so Morphia doesn't have to guess.

### Null discriminators

A document whose discriminator is stored as `null`, such as `{_t: null, name: "Ann"}`, no longer loads as an entity that uses a
discriminator. Morphia throws a `CodecConfigurationException` instead. In 2.x, most entities already rejected such a document. But
Morphia treated the null as a missing discriminator, and loaded the document as the type you asked for, when either of these was true:

- the entity had a `@PreLoad` or `@PostLoad` method, or an `@EntityListeners` class handling one of those events
- any global listener (an `EntityInterceptor` or `EntityListener`) was registered, for any event

A document without the discriminator field still loads as the type you asked for. The same applies to embedded documents.

Morphia doesn't write null discriminators, so these come from other tools or scripts. If your application loads such documents, fix
them before you upgrade. A `@PreLoad` listener can't, because the discriminator is read first. This finds them in a `users` collection,
with the default discriminator key:

```javascript
db.users.find({_t: {$type: "null"}})
```

Use `$type` here, since `{_t: null}` also matches documents without the field. Removing the field keeps the type those documents
loaded as in 2.x:

```javascript
db.users.updateMany({_t: {$type: "null"}}, {$unset: {_t: ""}})
```

If you know which entity a document holds, set the field to that entity's discriminator instead, so that queries limited to a type find
it too.

For an embedded document, use the path to its discriminator, such as `address._t`. For a list of them, update only the elements that
need it:

```javascript
db.users.updateMany({"addresses._t": {$type: "null"}}, {$unset: {"addresses.$[a]._t": ""}},
    {arrayFilters: [{"a._t": {$type: "null"}}]})
```

For a map, repeat the single-document form for each key.

### Dates stored as another type

Dates stored as something other than a BSON date, such as a number or a string of milliseconds, are no longer converted in some cases
where 2.x converted them. 2.x did this when the document's entity had a `@PreLoad` or `@PostLoad` method, or an `@EntityListeners`
class handling one of those events, or when any global listener was registered. That included the entities embedded in that document,
even ones without listeners of their own. Everywhere else, 2.x already behaved as 3.0 does:

| Property type | Stored as | 2.x, with such a listener | 3.0 |
|---|---|---|---|
| `Date`, `LocalDateTime` | 64-bit integer | loaded | still loads |
| `Date`, `LocalDateTime` | double, or a string such as `"1700000000000"` | loaded | loading the entity fails |
| `LocalDate` | 64-bit integer, double, or such a string | loaded | loading the entity fails |
| `List<Date>`, `Map<String, Date>` | 64-bit integers, doubles, or such strings | loaded as dates | loads, but holds the stored `Long`, `Double` or `String` values |

Check lists and maps with care: loading them doesn't fail, so the first sign is a `ClassCastException` when your code uses a value as a
`Date`.

Morphia stores all of these types as BSON dates, so other types come from other tools, scripts or older versions of your own model. If
your application loads such documents, convert them before you upgrade. This finds them for a `created` property in a `users`
collection, whether it holds one date or a list:

```javascript
db.users.find({created: {$type: ["long", "double", "string"]}})
```

For a single date, this converts them to the dates 2.x loaded:

```javascript
db.users.updateMany({created: {$type: ["long", "double", "string"]}},
    [{$set: {created: {$toDate: {$toLong: "$created"}}}}])
```

For a list, convert each element that isn't a date already:

```javascript
db.users.updateMany({visits: {$type: ["long", "double", "string"]}},
    [{$set: {visits: {$map: {input: "$visits", in: {
        $cond: [{$eq: [{$type: "$$this"}, "date"]}, "$$this", {$toDate: {$toLong: "$$this"}}]}}}}}])
```

Both updates stop with an error at a string that isn't a whole number, such as `"2024-01-31"`. 2.x couldn't load those either, so decide
what they should become first. The same goes for 32-bit integers, which the queries above leave out.

For an embedded document or a map, use the path to each value, such as `address.since` or `visitsByCity.paris`. A query on the map
itself doesn't look at its values.

### Whole numbers in generated commands

Morphia now writes small whole-number parameters as 32-bit integers, as the MongoDB documentation and the shell do. In 2.x it wrote
them as 64-bit integers:

- sort directions in `$setWindowFields`, `$fill`, `$top`, `$bottom`, `$topN`, `$bottomN` and `$sortArray`;
- `$skip`, `$limit` and `$sample`'s `size`;
- `$dateAdd` and `$dateSubtract`'s `amount`, `$shift`'s `by` and `$dateTrunc`'s `binSize`;
- the operands of `Filters.mod` when you pass whole numbers.

A value too large for 32 bits is still written as a 64-bit integer, and the server treats both alike, so queries and aggregations
return the same results. The difference shows only if you inspect the commands Morphia sends, for example in a command listener or in
captured BSON: such a value is now an Int32 where it used to be an Int64. Read it as a number of either width.

### Anonymous subclasses are stored as their parent

An anonymous subclass of an entity, such as `new User() {{ setName("x"); }}`, is now saved, loaded and queried as the entity it
extends. In 2.x it inherited `@Entity` and was mapped as an entity of its own. An anonymous class has no simple name, so with the
default collection naming, mapping it failed unless `@Entity` named a collection. When it did map, it was stored with its own
discriminator, an empty string with the default discriminator function or a name such as `com.example.Service$1` with
`DiscriminatorFunction.className()`, and it took part in `User`'s polymorphic queries as a subtype.

In 3.0 the anonymous subclass uses `User`'s discriminator, collection and codec, as a lazy reference's proxy class already did. The same
applies to a subclass the JVM marks as synthetic or hidden. A named subclass that a bytecode library generates is still mapped as
itself.

Documents that 2.x saved from an anonymous subclass don't carry `User`'s discriminator, so a query for `User` that filters on its
discriminator doesn't match them. If you saved entities that way, set those documents' discriminator to `User`'s, for example
`db.users.updateMany({_t: ""}, {$set: {_t: "User"}})` with the default discriminator key and function. Use the key and discriminator
your configuration or the entity's `@Entity` produces.

### Order of discriminators in queries

When a query is limited to an entity's type, Morphia adds a filter on the discriminator key, such as `{_t: {$in: [...]}}`, listing the
entity's discriminator and, with polymorphic queries, those of its subtypes. In 2.x the subtypes came in the order Morphia linked them
to the entity, which depended on the order your entities were mapped. They now come nearest first: the entity's own discriminator,
then its direct subtypes, then theirs. Subtypes at the same depth follow their parents' order, and siblings the order they were
mapped in.

The order doesn't change which documents an `$in` matches. It shows only where code compares query documents as text, such as a test
asserting on a logged or explained query.

### Find options in `explain()`

`query.explain()` now explains the find that `iterator()` runs. It applies the query's `FindOptions`: sort, limit, skip, projection,
hint, collation and the rest. In 2.x it applied only the options that choose where the query runs (the collection, read preference
and read concern) and explained the bare filter, so the plan could differ from the one the server used for the real query: a hinted
index, a sort stage or a limit didn't show up.

Nothing changes in what a query returns. The difference shows only where code reads the explain output, for example a test
asserting on the winning plan or on the number of documents examined: with a sort, limit or hint in the options, those can now
differ from what 2.x reported.

### Flags on regex patterns

A `java.util.regex.Pattern` passed to `Filters.regex(field, pattern)`, or to `pattern(..)` on `regexMatch`, `regexFind` and
`regexFindAll`, now keeps its flags: `Pattern.compile("pic", Pattern.CASE_INSENSITIVE)` is sent with the `i` option. 2.x sent only
the pattern's text and dropped the flags, so such a filter matched case-sensitively unless you also called `options("i")`.

Options you set yourself, with `options(..)` or with `caseInsensitive()` and its siblings on a filter, are added to the pattern's
flags. A query whose pattern carries flags can now match documents it didn't in 2.x.

MongoDB has regex options for five of Java's flags: `CASE_INSENSITIVE`, `MULTILINE`, `DOTALL`, `COMMENTS` and `UNICODE_CASE` (the
`i`, `m`, `s`, `x` and `u` options). Morphia rejects a pattern compiled with any other flag (`LITERAL`, `UNIX_LINES`, `CANON_EQ` or
`UNICODE_CHARACTER_CLASS`) with an `IllegalArgumentException` naming the flag, thrown by `Filters.regex(field, pattern)` or
`pattern(..)` itself, before any query runs. In 2.x such a pattern ran with the flag ignored. Remove the flag, or express it in
the pattern's text: `Pattern.quote(text)` in place of `LITERAL`, for example.

Only flags passed to `Pattern.compile` become options. Flags written inside the regex, such as `P(?i)IC`, stay in its text,
where the server applies them to their part of the pattern, and Morphia doesn't check them. 2.x sent them the same way. A flag
that is both passed to `Pattern.compile` and turned on inside the regex can't be told apart from the inline one and isn't sent:
use `options(..)` or `caseInsensitive()` for it.

The same goes for option letters passed to `options(..)` on a regex filter or on `regexMatch`, `regexFind` and `regexFindAll`:
any letter other than `i`, `m`, `s`, `x` and `u` throws an `IllegalArgumentException` naming it. In 2.x such letters were sent,
and the server failed the query with error 51108. A `null` or empty string still means no options.

### Filters on the same field

When a query, a `$match` stage, `$geoNear`'s `query`, `$graphLookup`'s `restrictSearchWithMatch` or an `$elemMatch` has several
filters on one field, 3.0 applies all of them. In 2.x before 2.5.4 and 2.4.22 a later filter could silently replace an earlier one:

| Filters | 2.x sent | 3.0 sends |
|---|---|---|
| `eq("tags", "red"), eq("tags", "blue")` | `{tags: "blue"}` | `{$and: [{tags: "red"}, {tags: "blue"}]}` |
| `gt("age", 100), gt("age", 50)` | `{age: {$gt: 50}}` | `{$and: [{age: {$gt: 100}}, {age: {$gt: 50}}]}` |
| `eq("age", 5), gt("age", 3)` | `{age: {$gt: 3}}` | `{age: {$eq: 5, $gt: 3}}` |

Different operators on one field, such as `gt("age", 3), lt("age", 10)`, were already combined, and still are. The same rules apply
to filters added in separate `filter()` calls, and to a filter on a field that a native query passed to `find()` also uses.
2.5.4 and 2.4.22 apply all of them as 3.0 does and send the same documents shown here, so code already on those releases sees no
change here.

Things to check:

- Such a query or stage can now match fewer documents than it did, or none. An update or delete that uses it changes fewer
  documents. If the code relied on the last filter winning, for example by adding a filter to override a default one, keep only the
  filter you want.
- A query that filters on `_id` or the discriminator key inside a top-level `and(..)` no longer gets a filter on the entity's type
  added, just as when that filter isn't wrapped in `and(..)`.

### Repeated update operators

An update that uses the same operator twice on one field now throws a `ValidationException` naming the operator and the field, before
anything is sent. In 2.x only the last one was sent, with no error: `inc("stars", 1), inc("stars", 2)` added 2, and
`push("tags", "a"), push("tags", "b")` pushed only `b`. One exception: 2.5.4 and 2.4.22 send every document value passed to
`pull(field, value)` on one field in a single `$pullAll`, together with the last `pullAll` on that field, so all of those were
applied. To keep that, combine them into one `pullAll(..)` (see [Documents in `pull()`](#documents-in-pull)).

This applies to `update(..)` and `modify(..)`, and to every operator, `set` included. A property's Java name and its stored name are
the same field. The same operator on different fields works as before.

`set(entity)` counts as a `set` of each field the entity stores, apart from its `@Version` property, so
`set(entity), set("stars", 5)` throws unless the entity has nothing to store for `stars`. If it has nothing, both are sent. In 2.x,
for an entity without a `@Version` property, the `set` of a field replaced the whole entity, whichever order they came in: only
`stars` was updated. Set the value on the entity instead, or drop the operator you don't want.

The bitwise operators are different operations, so `and`, `or` and `xor` can each be used once on the same field. All of them are now
sent, and the server applies them in the order you pass them. In 2.x only the last one was sent.

To fix an update that throws, decide what it should do:

| 2.x update | To apply every value | To keep what 2.x did |
|---|---|---|
| `inc("stars", 1), inc("stars", 2)` | `inc("stars", 3)` | `inc("stars", 2)` |
| `push("tags", "a"), push("tags", "b")` | `push("tags", List.of("a", "b"))` | `push("tags", "b")` |
| `addToSet("tags", "a"), addToSet("tags", "b")` | `addToSet("tags", List.of("a", "b"))` | `addToSet("tags", "b")` |
| `pull("tags", "a"), pull("tags", "b")` | `pullAll("tags", List.of("a", "b"))` | `pull("tags", "b")` |
| `pull("results", eq("score", 1)), pull("results", eq("score", 5))` | `pull("results", or(eq("score", 1), eq("score", 5)))` | `pull("results", eq("score", 5))` |
| `set("stars", 1), set("stars", 2)` | Not possible | `set("stars", 2)` |

Where one update can't express all of the values, such as two `push` calls with different modifiers, run separate updates. In code that
builds a list of operators, look for a default `set` that a later one overrides, and add only the one you want.

### Negated filters

`not()` now negates every filter that names a field, and `and(..)`, `or(..)` and `nor(..)`. 2.x ignored it, without an error, on
`mod`, `box`, `center`, `centerSphere`, `polygon`, `geoWithin`, `and`, `or` and `nor`, so `mod("qty", 4, 0).not()` matched the
documents whose `qty` is a multiple of 4.

A query with one of these filters now matches the documents it left out in 2.x, and an update or delete that uses it changes those
documents instead. Check that the `not()` is what the code means. To keep what 2.x did, remove it.

### Filters in `arrayFilter()`

`UpdateOptions.arrayFilter(..)` now writes each operator in full. 2.x sent only the operator's name and the filter's value,
which was wrong for some filters. These ran without an error, so an update that uses one can now change different elements:

| Array filter | 2.x | 3.0 |
|---|---|---|
| `exists("elem.grade")` | Matched the elements without a `grade` | Matches the elements with one |
| `exists("elem.grade").not()` | Matched the elements with a `grade` | Matches the elements without one |
| `regex("elem.name", "^a").caseInsensitive()` | Dropped the options, and any flags on a `Pattern`, so it was case-sensitive | Sends them |

If the code worked around `exists` by reversing it, reverse it back.

`elemMatch`, `and`, `or`, `nor`, `mod`, `box`, `center`, `centerSphere`, `polygon`, `geoWithin` and `geoIntersects` failed as
array filters in 2.x, and now work.

### Documents in `eq()`

`eq(field, value)` now compares with a value that is stored as a document, such as a `Document`, a `Map` or an embedded entity,
using `$eq`: `eq("n", new Document("$ne", null))` sends `{n: {$eq: {$ne: null}}}`. 2.x before 2.5.4 and 2.4.22 sent
`{n: {$ne: null}}`, so the server ran the operators in the value and the query matched every document whose `n` is set and isn't
`null`. When the value came from outside the application, such as a `Map` parsed from a request, the caller could choose the
operator. 2.5.4 and 2.4.22 send `$eq` as 3.0 does, except through the deprecated `field(..).equal(..)`, so code already using `eq`
on those releases sees no change here. Other values, such as numbers, strings, lists and `null`, are still sent bare, and they
match as before. This applies wherever `eq` is used: queries, `$match`, `$geoNear`'s `query`, `$graphLookup`'s
`restrictSearchWithMatch`, `$elemMatch` and `pull(field, filters)`.

A value without operators, such as `new Document("a", 1)`, matches the same documents as before. Things to check:

- Code that passed a document of operators to `eq` on purpose, such as `eq("n", new Document("$gt", 4))`, now matches only documents
  whose `n` is that document. Use the filter for the operator instead, here `gt("n", 4)`.
- Tests that compare query documents expect `{$eq: ..}` around a document value.

### Documents in `pull()`

`pull(field, value)` now removes only the array elements exactly equal to a value that is stored as a document, such as a
`Document`, a `Map` or an embedded entity, by sending it with `$pullAll`: `pull("items", new Document("name", "x"))` sends
`{$pullAll: {items: [{name: "x"}]}}`. 2.x before 2.5.4 and 2.4.22 sent `{$pull: {items: {name: "x"}}}`, which the server reads as
a condition, so it removed every element whose `name` is `"x"`, whatever its other fields, and a document of operators such as
`new Document("$ne", null)` removed every element that isn't `null`. When the value came from outside the application, such as a
`Map` parsed from a request, the caller could choose the condition. 2.5.4 and 2.4.22 send a document value with `$pullAll` as 3.0
does, except that they merge it with other document pulls and a `pullAll` on the same field, where 3.0 throws (see below). Other
values, such as numbers, strings, lists and `null`, are still sent bare and remove the same elements as before.
`pull(field, filters)` still takes a condition, and a document passed to `eq` in one is compared, as [above](#documents-in-eq).

Things to check:

- Code that pulls by part of an element now removes nothing unless an element has exactly those fields. Pass a filter instead:
  `pull("items", eq("name", "x"))` removes every element whose `name` is `"x"`, and several filters, such as
  `pull("items", eq("name", "x"), gt("qty", 5))`, must all match.
- Code that passed a document of operators on purpose, such as `pull("scores", new Document("$gt", 4))`, now removes only elements
  equal to that document. Use the filter for the operator instead, here `pull("scores", gt(4))`.
- An element must have the value's fields in the same order, nested documents included. An entity is written in the order 3.0
  stores its fields, and for a subclass that differs from 2.5: 3.0 writes the subclass's own fields before the ones it inherits. An
  element that 2.x stored may not match, so pull those with a filter on the fields that identify them.
- Because a document is sent as `$pullAll`, two document pulls on one field, or one with a `pullAll` on that field, throw a
  `ValidationException` naming `$pullAll` (see [Repeated update operators](#repeated-update-operators)). A document pull and a
  filter pull on one field in the same update are rejected by the server. Combine the values into one `pullAll(..)`, or the
  conditions into one `pull(..)` with filters.
- Tests that compare update documents expect `$pullAll` for a document value.
- The deprecated `UpdateOperations.removeAll(field, value)` still sends a document value as a `$pull` condition in every 2.x
  release, 2.5.4 and 2.4.22 included. Where code moves it to `pull(field, value)`, as in
  [Updates and find-and-modify](#updates-and-find-and-modify), and the value is a document, check what it was meant to remove: an
  exact element stays `pull(field, value)`, and part of an element or a document of operators becomes `pull(field, filters)`.

### Field names in aggregation filters

In 2.x an aggregation mapped entity field names to their stored names only in `$eq` filters, and only in a `$match` that was the
pipeline's first stage. Any other filter was sent as written, so `match(gte("year", 2000))` on a field stored as `release_year`
matched nothing. 3.0 maps every filter in `$match`, in `$geoNear`'s `query` and in `$vectorSearch`'s `filter` and `parentFilter`,
the way a query does, converting values such as references along with the names. As in a query, the filters inside an `$elemMatch`
aren't mapped, so they still need stored names. Mapping applies as long as every stage before the filter keeps the entity's shape:

- Stages that filter or order documents, or add, overwrite or remove fields, keep it: `$match`, `$sort`, `$limit`, `$skip`,
  `$sample`, `$geoNear`, `$vectorSearch`, `$rankFusion`, `$scoreFusion`, `$score`, `$addFields`, `$set`, `$unset`, `$unwind`,
  `$setWindowFields`, `$fill`, `$densify` and `$redact`. So do `$lookup` and `$graphLookup`, unless their `as` names a property of
  the entity or of one of its mapped subtypes.
- After any other stage, such as `$group`, `$project`, `$replaceRoot` or `$unionWith`, filters are sent as written, `$eq` included.

The input pipelines of `$rankFusion` and `$scoreFusion` are mapped the same way. Names that aren't entity fields are sent as written,
and so is a stored name. A filter on a field that `$addFields` or `$set` redefined is still mapped as the entity's field.
Things to check:

- A filter that used an entity field name in one of these stages, outside an `$elemMatch`, now matches what it was meant to. If code
  worked around the old behavior for such a filter, for example by filtering in Java afterwards, the workaround can go. Keep stored
  names inside `$elemMatch`.
- A filter on a path through a `@Reference` property, such as `gt("author.age", 40)`, now throws a `ValidationException`, as it does
  in a query. After a `$lookup` that writes the referenced documents over the property, the filter is sent as written and matches
  them.

### Legacy query, update and aggregation APIs

3.0 removes the query, update and aggregation APIs that 2.0 replaced. They were deprecated throughout 2.x, and the recipe can't
convert them because the replacements are shaped differently, so they need restructuring by hand. Code that already avoids 2.5's
deprecation warnings doesn't use any of them.

#### Criteria queries

The fluent criteria API (`field()`, `criteria()`, `and()`, `or()` and the string form of `filter()`) is gone. Build queries from
`dev.morphia.query.filters.Filters` and pass them to `filter(Filter...)`. Filters passed to one `filter()` call, or to several calls,
are combined with `$and`.

```java
// 2.5
Query<Hotel> query = datastore.find(Hotel.class);
query.field("stars").greaterThanOrEq(4);
query.or(
    query.criteria("city").equal("Paris"),
    query.criteria("city").equal("London"));
query.filter("price <", 300);

// 3.0
Query<Hotel> query = datastore.find(Hotel.class)
    .filter(gte("stars", 4),
        or(eq("city", "Paris"), eq("city", "London")),
        lt("price", 300));
```

| 2.5                                                         | 3.0                                                                      |
|-------------------------------------------------------------|--------------------------------------------------------------------------|
| `field(f)` / `criteria(f)` + `equal(v)`, `notEqual(v)`      | `eq(f, v)`, `ne(f, v)`                                                   |
| `greaterThan`, `greaterThanOrEq`, `lessThan`, `lessThanOrEq` | `gt`, `gte`, `lt`, `lte`                                                |
| `exists()`, `doesNotExist()`                                | `exists(f)`, `exists(f).not()`                                           |
| `in(v)`, `hasAnyOf(v)`; `notIn(v)`, `hasNoneOf(v)`          | `in(f, v)`; `nin(f, v)`                                                  |
| `hasAllOf(v)`, `hasThisOne(v)`, `sizeEq(n)`                 | `all(f, v)`, `eq(f, v)`, `size(f, n)`                                    |
| `mod(d, r)`, `type(t)`, `elemMatch(..)`                     | `mod(f, d, r)`, `type(f, t)`, `elemMatch(f, filters...)`                 |
| `startsWith`, `endsWith`, `contains` and their `IgnoreCase` forms | `regex(f, pattern)`, with `.caseInsensitive()` for the `IgnoreCase` forms |
| `near`, `nearSphere`, `within`, `intersects`                | `near`, `nearSphere`, `geoWithin`, `geoIntersects`                       |
| `and(criteria...)`, `or(criteria...)`                       | `and(filters...)`, `or(filters...)`                                      |
| `filter("field op", value)`                                 | the matching `Filters` method                                            |
| `where(js)` (`WhereCriteria`)                               | `where(js)`                                                              |
| `search(text)`, `search(text, language)`                    | `filter(text(text))`, `filter(text(text).language(language))`            |

See [Query Filters](../query-filters/) for the full list. These types are gone with the criteria API: `FieldEnd`, `Criteria`,
`CriteriaContainer`, `CriteriaJoin`, `FilterOperator`, `WhereCriteria`, `AbstractCriteria`, `LegacyQueryFactory`,
`AbstractQueryFactory` and `LegacyQueryCodec`.

`QueryFactory` and `DefaultQueryFactory` are now internal, and custom query factories are no longer supported. Remove any
`morphia.query-factory` setting or `queryFactory(..)` call that names your own factory. `MorphiaConfig.legacy()` still applies the
legacy mapping settings, but it no longer switches queries to the legacy API.

#### Running queries and reading ids

| 2.5                                  | 3.0                                                                                  |
|--------------------------------------|--------------------------------------------------------------------------------------|
| `query.find()`, `query.find(options)` | `query.iterator()`; pass the options to `datastore.find(Type.class, options)`       |
| `query.retrieveKnownFields()`        | `datastore.find(Type.class, new FindOptions().projection().knownFields())`           |
| `query.keys()`, `query.keys(options)` | a query that projects only `_id`, reading the id from each entity                   |

```java
// 2.5
List<Key<Hotel>> keys = datastore.find(Hotel.class).filter(eq("city", "Paris")).keys().toList();

// 3.0
List<ObjectId> ids = datastore.find(Hotel.class, new FindOptions().projection().include("_id"))
    .filter(eq("city", "Paris"))
    .stream()
    .map(Hotel::getId)
    .toList();
```

`Key` itself is gone in 3.0; see [Options, keys, geo types and annotations](#options-keys-geo-types-and-annotations).

#### Updates and find-and-modify

`UpdateOperations`, `Datastore.createUpdateOperations()` and `Datastore.update()` are gone, along with the `Update` and `Modify`
types that `query.update(..)` and `query.modify(..)` returned in 2.x, and `Updates`. Build the update from
`dev.morphia.query.updates.UpdateOperators` and pass it to `query.update(..)`, which runs it and returns the driver's
`UpdateResult`.

**The default changed from updating every matching document to updating one.** `Datastore.update(query, operations)` updated
every document the query matched. `query.update(..)` updates only the first, so pass `new UpdateOptions().multi(true)` to keep the
old behavior.

```java
// 2.5
UpdateOperations<Hotel> ops = datastore.createUpdateOperations(Hotel.class)
    .inc("stars")
    .set("lastUpdated", now);
datastore.update(datastore.find(Hotel.class).filter(eq("city", "Paris")), ops);

// 3.0
datastore.find(Hotel.class)
    .filter(eq("city", "Paris"))
    .update(new UpdateOptions().multi(true), inc("stars"), set("lastUpdated", now));
```

| 2.5 `UpdateOperations` method              | 3.0 `UpdateOperators` method        |
|--------------------------------------------|-------------------------------------|
| `set`, `setOnInsert`, `unset`              | `set`, `setOnInsert`, `unset`       |
| `inc`, `dec`, `max`, `min`                 | `inc`, `dec`, `max`, `min`          |
| `push`, `addToSet`                         | `push`, `addToSet`                  |
| `removeFirst(f)`, `removeLast(f)`          | `pop(f).removeFirst()`, `pop(f)`    |
| `removeAll(f, value)`                      | `pull(f, value)`, or `pullAll(f, values)` for a list; for a document value, see [Documents in `pull()`](#documents-in-pull) |
| `disableValidation()`, `enableValidation()` | `query.disableValidation()`, `query.enableValidation()` |

| 2.5                                                   | 3.0                                                                         |
|-------------------------------------------------------|-----------------------------------------------------------------------------|
| `datastore.update(query, ops[, options])`             | `query.update([options,] operators...)`                                     |
| `datastore.findAndModify(query, ops[, options])`      | `query.modify([options,] operators...)`                                     |
| `datastore.findAndDelete(query[, options])`           | `query.findAndDelete([new FindAndDeleteOptions()...])`                      |
| `query.update(..).execute([options])`, `query.modify(..).execute([options])` | `query.update([options,] ..)`, `query.modify([options,] ..)` |

`query.modify(..)` returns the document as it was before the update unless you ask for the new one. `datastore.findAndModify(query,
ops)` returned the updated document, so pass `new ModifyOptions().returnDocument(ReturnDocument.AFTER)` to keep that. The 2.x
`FindAndModifyOptions` maps to `ModifyOptions` for `modify()`, which the recipe changes for you, and to
`FindAndDeleteOptions` for `findAndDelete()`, which it doesn't.

The recipe's `UpdateExecute` step only rewrites `update(..).execute(..)` and `modify(..).execute(..)` written as one chain, and
`UpdateReturnType` retypes variables declared as `Update<T>`. Neither touches code built on `UpdateOperations`, which needs these
changes by hand, and an `Update` or `Modify` held in a variable needs checking because the update now runs where it's assigned.

#### The pre-2.0 aggregation pipeline

`Datastore.createAggregation()`, `AggregationPipeline` and `AggregationPipelineImpl` are gone. Start the aggregation with
`datastore.aggregate(..)` and pass the stages to `pipeline(..)`. The old builders in `dev.morphia.aggregation` and
`dev.morphia.query` have replacements in `dev.morphia.aggregation.stages`, but their APIs differ, so each use has to be rewritten:

| 2.5                                                                   | 3.0                                                                           |
|-----------------------------------------------------------------------|-------------------------------------------------------------------------------|
| `createAggregation(Type.class)`                                       | `aggregate(Type.class)`, or `aggregate(Type.class, Target.class)`             |
| `match(query)`                                                        | `match(filters...)`                                                           |
| `group(..)` with `dev.morphia.aggregation.Group` and `Accumulator`    | `Group.group(id("$field")).field(name, accumulator)`, with `AccumulatorExpressions`; field references in 3.0 expressions start with `$` |
| `project(..)` with `dev.morphia.aggregation.Projection`               | `Projection.project().include(..)`, `exclude(..)`, `suppressId()`             |
| `geoNear(..)` with `dev.morphia.aggregation.GeoNear` and `GeoNearBuilder` | `GeoNear.geoNear(point)` and its setters                                  |
| `bucket(field, boundaries[, BucketOptions])`                          | `Bucket.bucket().groupBy("$field").boundaries(..).defaultValue(..).outputField(..)` |
| `bucketAuto(field, count[, BucketAutoOptions])`                       | `AutoBucket.autoBucket().groupBy("$field").buckets(count).granularity(..).outputField(..)` |
| `BucketAutoOptions.Granularity`                                       | the driver's `com.mongodb.client.model.BucketGranularity`                    |
| `lookup(from, localField, foreignField, as)`                          | `Lookup.lookup(from).localField(..).foreignField(..).as(..)`                  |
| `limit`, `skip`, `sample`, `sort`, `sortByCount`, `unwind`            | the `stages` factory of the same name, such as `limit(n)` or `unwind(field)` |
| `aggregate(Target.class[, options])`                                  | `aggregate(Type.class, Target.class[, options])` ... `.iterator()`            |
| `out(..)`                                                             | an `Out.out(..)` stage at the end of the pipeline, which runs it              |

```java
// 2.5
Iterator<Author> authors = datastore.createAggregation(Book.class)
    .group("author", grouping("books", push("title")))
    .aggregate(Author.class);

// 3.0
Iterator<Author> authors = datastore.aggregate(Book.class, Author.class)
    .pipeline(group(id("$author"))
        .field("books", push("$title")))
    .iterator();
```

See [Aggregations](../aggregations/) and [Aggregation Stages](../aggregation-stages/) for each stage's API.

### Options, keys, geo types and annotations

#### Options getters

Morphia's options classes are builders in 3.0: you set values on them and pass them in, but you can't read the values back. These
getters were deprecated in 2.x and are gone:

| Class               | Removed                                                                                               |
|---------------------|-------------------------------------------------------------------------------------------------------|
| `FindOptions`       | `getAllowDiskUse()`, `getBatchSize()`, `getCollation()`, `getComment()`, `getCursorType()`, `getHint()`, `getLimit()`, `getMax()`, `getMaxAwaitTime()`, `getMaxTime()`, `getMin()`, `getSkip()`, `getSort()`, `isNoCursorTimeout()`, `isOplogReplay()`, `isPartial()`, `isReturnKey()`, `isShowRecordId()` |
| `DeleteOptions`     | `isMulti()`                                                                                           |
| `UpdateOptions`     | `isMulti()`                                                                                           |
| `InsertManyOptions` | `getBypassDocumentValidation()`, `getOptions()`, `isOrdered()`                                        |
| `InsertOneOptions`  | `getBypassDocumentValidation()`, `getOptions()`                                                       |
| `AggregationOptions` | `allowDiskUse()`, `batchSize()`, `bypassDocumentValidation()`, `collation()`, `hint()`, `maxTimeMS()` with no arguments; the setters that take a value remain |

There are no public replacements. The accessors that remain, such as `UpdateOptions.multi()`, `FindOptions.copy()` and
`InsertOneOptions.writeConcern()` with no arguments, are marked `@MorphiaInternal` and may change without notice. If your code needs
a value back, such as a page size it set on a `FindOptions`, keep it in a variable of your own.

`CountOptions`, `DeleteOptions`, `UpdateOptions` and `ModifyOptions` still extend the driver's options classes, so the getters they
inherit still compile. For example, `CountOptions.getMaxTime(TimeUnit)` now comes from the driver's `CountOptions`.

#### Changed signatures

Some factories now return a more general type. Calls that chain or pass the result on still compile; a variable declared with the
2.x type doesn't, so declare it with the new type instead:

| 2.5 return type                                                       | 3.0 return type                         |
|-----------------------------------------------------------------------|-----------------------------------------|
| `DateExpression`, from `DateExpressions.year(..)`, `month(..)`, `dayOfMonth(..)`, `hour(..)`, `toDate(..)` and the other date parts | `Expression` |
| `MathExpression`, from `MathExpressions.add(..)`                      | `Expression`                            |
| `ShiftExpression`, from `WindowExpressions.shift(..)`                 | `Expression`                            |
| `ArrayFilterExpression`, from `ArrayExpressions.filter(..)`           | `FilterExpression`, which keeps `as(..)` |
| `LogicalFilter`, from `Filters.and(..)`, `or(..)` and `nor(..)`       | `Filter`                                |
| `AddToSetOperator`, from `UpdateOperators.addToSet(..)`               | `UpdateOperator`                        |

The recipe's `LogicalFilterAdd` step folds `Filters.and().add(..)` chains into the factory's arguments, since `Filter` has no `add`.

Other changes:

- `SystemVariables` constants, such as `ROOT`, `CURRENT` and `NOW`, are `String`s rather than `Expression`s. The stage and expression
  methods that can use a system variable take an `Object` and accept the constants as they are, including `ReplaceRoot.field(..)`,
  `Merge.let(..)` and `Redact.redact(..)`.
- `WindowExpressions.shift(Expression, long, Expression)` takes `Object` for the output and default, and there's a new
  `shift(output, by)` for when you don't need a default.
- `AccumulatorExpressions.accumulator(..)` takes a `List<Object>` for the arguments passed to the accumulate function, and
  `AccumulatorExpression.initArgs(..)` takes one for the init function's. A list built in the call still compiles; a variable of type
  `List<Expression>` doesn't, so declare it as `List<Object>`.
- `Filters.comment(String field, Object value)` is now `Filters.comment(String comment)`. `$comment` attaches a comment to the query
  rather than testing a field, so it never needed a field name.
- `Filters.jsonSchema(String field, Object value)` is gone. 2.x ignored the field and parsed `value.toString()` as the schema's
  JSON, so pass the schema as a `Document`: `jsonSchema("name", schemaJson)` becomes `jsonSchema(Document.parse(schemaJson))`.
  `$jsonSchema` checks the whole document, so it never needed a field name either.
- `FindOptions.hint(DBObject)`, `max(DBObject)` and `min(DBObject)` are gone. Pass a `Document` instead, or a string index name for
  `hint`.
- `Sort.NATURAL` is internal. Use `Sort.naturalAscending()` or `Sort.naturalDescending()`.
- `Type.JAVASCRIPT_WITH_SCOPE` is gone from the types `Filters.type(..)` accepts, since MongoDB deprecated that BSON type. To find
  documents that still hold one, query with a native `Document` such as `{field: {$type: "javascriptWithScope"}}`.

#### Keys, `AdvancedDatastore` and `InsertOptions`

`Key` and `KeyCodec` are gone. A `Key<T>` was stored as a DBRef (`$ref` and `$id`). Depending on what you used it for:

- to refer to another entity, make the field that entity's type and annotate it with `@Reference`, which also stores a DBRef unless
  you set `idOnly = true`. See [References](../references/).
- to hold or pass around an id, use the id's own type, such as `ObjectId`.
- to read ids from a query, project `_id` as shown in [Running queries and reading ids](#running-queries-and-reading-ids).

`AdvancedDatastore` is gone. Use `Datastore`:

| 2.5 `AdvancedDatastore`                    | 3.0                                                                                    |
|--------------------------------------------|----------------------------------------------------------------------------------------|
| `createQuery(Type.class, document)`        | `find(Type.class, document)`                                                           |
| `createAggregation(collection, Type.class)` | `aggregate(Type.class, AggregationOptions.aggregationOptions().collection(collection))` |
| `createUpdateOperations(Type.class, dbObject)` | build the update with `UpdateOperators`, see [Updates and find-and-modify](#updates-and-find-and-modify) |
| `createRef(Type.class, id)`, `createRef(entity)` | the driver's `new DBRef(collection, id)`, or an `@Reference` field                |
| `insert(entity, InsertOptions)`, `insert(list, InsertOptions)` | `insert(entity, InsertOneOptions)`, `insert(list, InsertManyOptions)`  |
| `queryByExample(collection, example)`      | `queryByExample(example)`, which queries the example's own collection                  |

`DatastoreImpl` was internal in 2.5 and is gone in 3.0. Use `Datastore`. The recipe changes `DatastoreImpl` to `Datastore` and drops
Java casts it no longer needs; a Kotlin `as DatastoreImpl` becomes `as Datastore`, since it also checks for null, and you can
remove it where the expression is already a non-null `Datastore`. It marks a `new DatastoreImpl(..)`, a class that extends `DatastoreImpl`, and a method or
property that 2.5's `Datastore` doesn't have. Migrate those by hand: create the datastore with `Morphia.createDatastore(..)`, wrap a
`Datastore` instead of extending it, and replace a marked call with its 3.0 equivalent, such as the `AdvancedDatastore` replacements
above, where there is one. The marks only cover what `Datastore` lacked in 2.5: a `Datastore` method that changed in 3.0 is covered
by its own section of this guide.

```java
// 2.5
DatastoreImpl datastore = (DatastoreImpl) Morphia.createDatastore(client, "db");

// 3.0
Datastore datastore = Morphia.createDatastore(client, MorphiaConfig.load().database("db"));
```

```kotlin
// 2.5
val datastore = Morphia.createDatastore(client, "db") as DatastoreImpl

// 3.0: the recipe leaves `as Datastore`, which this example drops since createDatastore(..) never returns null
val datastore = Morphia.createDatastore(client, MorphiaConfig.load().database("db"))
```

`InsertOptions` is gone. Use `InsertOneOptions` when saving or inserting one entity and `InsertManyOptions` for a list. Both have
`writeConcern(..)` and `bypassDocumentValidation(..)`, and `InsertManyOptions` has `ordered(..)`. `save(Iterable, InsertOptions)`
becomes `save(List, InsertManyOptions)`, so copy an `Iterable` that isn't a `List` into one first. The recipe's
`DatastoreSaveInsertOptions` step converts an `InsertOptions` that's created in the `save()` call, and copies a `Collection` into an
`ArrayList`. See
[Removed `Datastore` overloads](#removed-datastore-overloads).

#### Listeners and codecs

`AbstractEntityInterceptor` is gone. Its no-op methods moved to the interface in 2.x, and the per-event listener interfaces replace it
in 3.0. The recipe's `EntityInterceptor` to `EntityListener` change doesn't reach classes that extend `AbstractEntityInterceptor`,
so change them by hand: drop the `extends` and implement the interface for each event the class handles, as described in
[Entity listeners](#entity-listeners).

```java
// 2.5
public class AuditListener extends AbstractEntityInterceptor {
    @Override
    public void prePersist(Object entity, Document document, Datastore datastore) { ... }
}

// 3.0
public class AuditListener implements PrePersistListener<Object> {
    @Override
    public void prePersist(Object entity, Datastore datastore) { ... }
}
```

`MorphiaMapCodecProvider` is gone. Morphia encodes `Map` properties itself, so remove any reference to it.

The `codecProvider` setting, which took a single `CodecProvider`, is now `codecProviders` and takes a list. The recipe renames
`morphia.codec-provider` to `morphia.codec-providers` in `.properties` files and changes `codecProvider(provider)` calls to
`codecProviders(List.of(provider))`. Rename the setting by hand anywhere else you set it, such as a system property or an environment
variable. Morphia refuses to start while the old name is still set anywhere, and the error names the new one. Code that reads `codecProvider()` from a `MorphiaConfig` should read `codecProviders()`, which returns
`Optional<List<CodecProvider>>`. See [User-defined Codecs](../configuration/#user-defined-codecs).

#### Geo types

Everything in `dev.morphia.geo` is gone, along with `dev.morphia.query.Shape`. These were deprecated in 2.0 in favor of the driver's
GeoJSON types in `com.mongodb.client.model.geojson`, which the 3.0 filters and the `GeoNear` stage take. Changing the imports isn't
enough: the driver types are built with constructors and `Position`s rather than Morphia's factories, and a `Position` takes the
longitude first.

```java
// 2.5
import dev.morphia.geo.Point;
import static dev.morphia.geo.PointBuilder.pointBuilder;

Point paris = pointBuilder().latitude(48.8566).longitude(2.3522).build();

// 3.0
import com.mongodb.client.model.geojson.Point;
import com.mongodb.client.model.geojson.Position;

Point paris = new Point(new Position(2.3522, 48.8566));   // longitude, latitude
```

| 2.5                                                         | 3.0                                                                                |
|-------------------------------------------------------------|------------------------------------------------------------------------------------|
| `PointBuilder` (`latitude(..)`, `longitude(..)`)            | `new Point(new Position(longitude, latitude))`                                     |
| `GeoJson.lineString(points...)`                             | `new LineString(positions)`                                                        |
| `GeoJson.polygon(points...)`, `polygon(exterior, interiors...)` | `new Polygon(positions)`, `new Polygon(new PolygonCoordinates(exterior, holes...))` |
| `GeoJson.multiPoint(..)`, `multiLineString(..)`, `multiPolygon(..)` | `new MultiPoint(..)`, `new MultiLineString(..)`, `new MultiPolygon(..)`    |
| `GeoJson.geometryCollection(..)`, `Geometry`                | `new GeometryCollection(..)`, `Geometry`                                           |
| `CoordinateReferenceSystem`, `NamedCoordinateReferenceSystem` | the driver classes of the same names                                            |
| `Point.getLatitude()`, `getLongitude()`                     | `point.getPosition().getValues().get(1)`, `.get(0)`                                |
| `Shape.box(..)`, `center(..)`, `centerSphere(..)`, `polygon(..)` | `Filters.box(field, ..)`, `center(field, ..)`, `centerSphere(field, ..)`, `polygon(field, ..)` |

On 2.5, `Point.convert()` returns the equivalent driver `Point`, so you can switch call sites over before you upgrade.

#### Annotations

| 2.5                               | 3.0                                                                                       |
|-----------------------------------|-------------------------------------------------------------------------------------------|
| `@Embedded`                       | `@Entity` with no `@Id` (the recipe makes this change); see [`@Embedded` removed](#embedded-removed) |
| `@NotSaved`                       | `@LoadOnly` (the recipe makes this change)                                                |
| `@experimental.Constructor`       | nothing (the recipe removes it). See [Constructors](../mapping/#constructors) for how Morphia picks one |
| `@Converters`, `@Handler`         | no replacement. Register a codec provider instead: see [User-defined Codecs](../configuration/#user-defined-codecs) and [Property Codecs](../configuration/#property-codecs) |

### Extension SPI and internal constructors

This section matters if you constructed Morphia's stage, expression or filter classes directly, extended Morphia's internals, or
read values back from the objects the factories return, for example with `Sort.getField()` or through one of the expression types
listed below. Code that only builds pipelines and queries through the static factories isn't affected.

#### Use the static factories instead of constructors

The public constructors of every aggregation stage, and of most classes in `dev.morphia.aggregation.expressions.impls`, are now
internal. Create them with their static factories instead:

| 2.5                                                    | 3.0                                                                      |
|--------------------------------------------------------|--------------------------------------------------------------------------|
| `new Group()`, `new Match()`, `new Sort()`, and the other classes in `dev.morphia.aggregation.stages` | the stage's factory: `Group.group()`, `Match.match(..)`, `Sort.sort()`, `Unwind.unwind(..)`, and so on |
| `new Group.GroupId()`                                  | `Group.id()`, `Group.id(..)`                                             |
| `new Densify.Range(..)`                                | `Densify.Range.bounded(..)`, `full(..)`, `partition(..)`                 |
| `new DateToString()`, `new IfNull()`, and the other `expressions.impls` classes | the factory in the matching `*Expressions` class, such as `DateExpressions.dateToString()` or `ConditionalExpressions.ifNull()` |
| `new dev.morphia.query.Sort(..)`                       | `Sort.ascending(field)`, `Sort.descending(field)`, `naturalAscending()`, `naturalDescending()` |
| `new TextSearchFilter(..)`                             | `Filters.text(..)`                                                       |
| `new CurrentDateOperator(..)`                          | `UpdateOperators.currentDate(field)`                                     |
| `new MorphiaCursor(..)`                                | `query.iterator()`, or `aggregation.iterator()`                          |

Subclassing `Stage` to add a custom stage is no longer supported, since its constructor is internal too.

These accessors are also now internal: `ArraySlice.getLimit()` and `getSkip()`, `dev.morphia.query.Sort.getField()` and `getOrder()`,
`RegexFilter.pattern()`, and `Projection.map(Mapper, Class)`, which turned a projection into its query document. Pass the pattern to
`Filters.regex(field, pattern)` instead, and let Morphia encode projections: build one with `FindOptions.projection()`. `ArrayExpressions.array(Expression...)` is
gone; `array(Object...)` remains, returns an `Expression`, and is marked `@MorphiaExperimental`.

#### Custom filters, expressions and conventions

Encoding moved out of the filter and expression classes into codecs that Morphia registers itself. As a result:

- `encode()` is gone from the `expressions.impls` classes that had it, such as `DateToString`, `IfNull` and `SwitchExpression`, and
  from `RegexFilter` and `TextSearchFilter`.
- `Filter.writeNamedValue()` and `writeUnnamedValue()` are gone, and `Filter.getValue()`, `setValue()` and `path()` are internal.
- Getters that only served encoding are gone: `CurrentDateOperator.toTarget()`, `CurrentDateOperator.TypeSpecification.toTarget()`,
  `IfNull.getDocument()`, `getReplacement()` and `getTarget()`, and `ConvertType.getIdentifier()`. `DateToParts.timezone(Expression)`
  is replaced by `timezone(Object)`.
- These `expressions.impls` types are now internal: `Accumulator`, `ArrayExpression`, `ArrayLiteral`, `EndResultsExpression`,
  `ExpMovingAvg`, `FieldHolder`, `Fields`, `FunctionExpression`, `LiteralExpression`, `MathExpression`, `MetaExpression`,
  `NRankedResultsExpression`, `RankedResultsExpression`, `ReduceExpression`, `ReplaceExpression`, `SetFieldExpression`,
  `ShiftExpression`, `UnsetFieldExpression` and `ValueExpression`.

There's no supported way to plug in your own filter or expression encoding. If you subclassed a filter or expression to change what
it writes:

- for a query filter, build the same condition from `Filters`, using `Filters.expr(..)` to compare with aggregation expressions,
  or pass a native `Document` query to `datastore.find(Type.class, document)`.
- for an expression used in a pipeline stage, such as a `Group.field(..)` accumulator, rebuild it from the expression factories in
  `dev.morphia.aggregation.expressions`. If they can't express it, 3.0 has no replacement; please
  [file an issue](https://github.com/MorphiaOrg/morphia/issues) describing what you need.

`MorphiaConvention.apply(Mapper, EntityModelBuilder)` is gone. `MorphiaConvention` now extends `MappingConvention<EntityModel>`, so a
convention implements `apply(Mapper, EntityModel)` and works on the finished model. `MapperOptions.Builder.addConvention()` went
away with `MapperOptions`, so register conventions with `ServiceLoader`: list them in
`META-INF/services/dev.morphia.mapping.conventions.MorphiaConvention`, or, in a named module, declare
`provides dev.morphia.mapping.conventions.MorphiaConvention with ...` in `module-info.java`. See
[Some notes on ServiceLoader](../configuration/#some-notes-on-serviceloader).

#### Mapping internals

`InstanceCreatorFactory` and `MappingValidator` are now internal. The `EntityAndEmbed`, `EntityOrEmbed` and `MultipleId` class rules,
`ValidationExtension.hasAnnotation()` and `OnEntityListenerAdapter` are gone, with no replacement. `ValidationExtension` is a
`PrePersistListener`, so its `prePersist(Object, Document, Mapper)` is now `prePersist(Object, Datastore)`.

A custom `DiscriminatorFunction` overrides `compute(Class<?> type)`, which receives the entity's class, instead of
`compute(EntityModelBuilder)`, and must be `public`. The recipe makes this change when the method uses the builder only for
`builder.type()`. It marks the method for you to finish by hand when the body uses more of the builder, already refers to something
named `type`, or holds a nested class. Register the function with `MorphiaConfig.discriminator(..)`.

### Critter criteria classes

This only concerns projects that used the standalone critter plugin (`dev.morphia.critter`), which generated a
`<Entity>Criteria` class per entity with filter and update operators on the end of each chain. That plugin doesn't work with
Morphia 3.0, so its generated classes have to go. Nothing else in a migration calls for criteria classes.

The replacement that needs nothing new is the field name itself: `InvoiceCriteria.total().gt(100)` becomes `gt("total", 100)`,
`PersonCriteria.age().inc()` becomes `inc("age")`, and a `String` constant such as `InvoiceCriteria.id` becomes its value.

If you'd rather keep generated paths, Morphia 3.0 has its own [criteria classes](../criteria/). They are optional and
experimental, and they differ from the old ones:

* A chain ends in `.path()`, which returns the field name, and has no operators: `gt(InvoiceCriteria.total().path(), 100)`.
* `path()` returns the name the property is stored under, where it used to return the Java name.
* There are no `String` constants.
* The classes live in the entity's package, not in a `criteria` subpackage or a configured `criteriaPackage`.
* They come from an annotation processor in the `morphia-critter` artifact, listed under the compiler's annotation processor
  path, not from a plugin goal.

### Experimental features

Sharding (`@ShardKeys`, `@ShardKey`, `@ShardOptions` and `Datastore.shardCollections()`), external types (`@ExternalEntity` and
`@IdField`) and Morphia's configuration (`MorphiaConfig`) are no longer experimental. Their APIs now follow the same compatibility rules
as the rest of Morphia's public API.

[Criteria classes](../criteria/) are new in 3.0, optional and experimental.

The items that remain experimental are grouped by feature, and the javadoc notice on each one names the feature it belongs to. A feature
leaves experimental status as a whole, so every item that names it graduates in the same release.

## Migrating to 2.5
Morphia 2.5 is primarily a driver upgrade.  Changes in the driver are incompatible with the 2.4 driver and so Morphia 2.5 requires a
driver version of 5.x or greater.  If you need a 4.x driver for some reason, you can use Morphia 2.4.x.  The 2.5.x series can only
support 5.x and greater.  In preparation for 3.0, deprecations will be incrementally made in the 2.5.x line with replacements where
feasible.  Updating away from these deprecations will make the transition to 3.0 much smoother.  In the cases where the replacements can
not feasibly be provided, migration scripts will be available as part of the 3.0 release to help reduce the impact of such changes.

{{< admonition type="note" title="Supported versions" >}}
As of the 3.0.0 release, bug fixes go to the 2.5.x and 3.0.x lines only; 2.4.x is no longer supported. See
[Supported Versions](../issues-help/#supported-versions).
{{< /admonition >}}

## Migrating to 2.4

### Configuration
Morphia 2.4 introduces file-based configuration instead of the programmatic configuration currently in use.  The file
should live in your build's resources folder and be named `META-INF/morphia-config.properties`.  More information can be found in
[configuration section](../configuration/).  This new approach is optional but in order to aid in your migration to the new
configuration file, you can manually generate that content by calling
`MapperOptions#toConfigFormat(String database, boolean showComplete)` on your instance.  This will return a `String` which can be copied
in to your configuration file.

`MorphiaConfig` is the programmatic option that replaces the `MapperOptions` class.  This class is a builder for the configuration and
works the same way as the `MapperOptions.Builder` class.  This class is immutable which allows for safe sharing between `Datastore`
instances should you need to do so.  If you create a `META-INF/morphia-config.properties` file, you can load that configuration using
`MorphiaConfig#load()` which will return a `MorphiaConfig` instance configured according to the contents of that file.

### Deprecations
    "Man Plans and God Laughs."
        -- old Yiddish adage

The 2.4.0 release, and any subsequent patch releases, will be the last of the 2.x releases as attention is turned toward a major 3.0
release.  Consequently, now is the time to replace any uses of deprecated elements with their recommended replacements.  Should you find
a deprecated element without a documented replacement, please file [an issue](https://github.com/MorphiaOrg/morphia/issues).  There are a
handful of deprecations that currently have no replacement but are deprecated to serve as a bit of heads up that, e.g., the return type is
shifting and that it will need attention after the upgrade to 3.0.

## Migrating to 2.3

### Experimental packages

To address various issues in older APIs, some new packages were introduced under an `experimental` subpackage.  These packages have had
sufficient time to bake and are being promoted out of experimental status in 2.3.  Unfortunately, there isn't a feasible, non-breaking
way to do this so upgrading to 2.3 is a mild breaking change.  The good news is that these breaks can be fixed by doing a global
removal of `.experimental`.  This should fix all the cases where Morphia has promoted these packages.

There are, however, two options being provided that might help with this process.  As always, make sure to commit any of your changes before using an external tool to mass update your code.  And, of course, examine the changes afterward to ensure no breakages.

#### OpenRewrite

The first tool is [openrewrite](https://github.com/openrewrite).  This is a powerful, general purpose tool for updates and migrations of
all sorts.  In our case, it's primarily just removing the `experimental` segment out of a few packages.  To use this script, download the
[script](https://github.com/MorphiaOrg/morphia/blob/master/upgrading/UpgradeFrom22to23.yml) and save it as `rewrite.yml` in the root of
your project.  Once that is done, run the following command:

```shell
mvn org.openrewrite.maven:rewrite-maven-plugin:4.37.0:runNoFork -DactiveRecipes=dev.morphia.UpgradeFrom22to23
```

This script will update the packages to reflect their new names.  It will also update your pom to the latest Morphia version for you
if that has not been updated yet.

#### jbang

Alternately, if you have [jbang](https://www.jbang.dev/) installed, you can run a script to do this work for you.  It's a little more brute
force than the openrewrite approach (it's literally just doing string replacements) but might be necessary in some cases.  If you're a
kotlin user, you'll want to use this approach as openrewrite does not currently support kotlin source files.  To run this script, use the
following command:

```shell
jbang https://github.com/MorphiaOrg/morphia/blob/master/upgrading/UpgradeFrom22to23.kt
```

You will likely be asked to specify the level of trust you have for this script and the MorphiaOrg github organization.  Choose whichever
level you're comfortable with.

Whichever path you choose, even if that's manually doing the updates yourself, make sure to examine the diffs and run your tests to make
sure nothing was broken.  Though these approaches have both been tested on a number of projects, user code and project structures can be
wildly different and some unhandled corner cases might arise.

{{< admonition type="note" title="Note" >}}
In the future such "experimental" items, the ones that need a little time to "bake" and get real world usage and feedback, will be marked
with `@MorphiaExperimental` and javadoc'd as experimental.  When you see these items, they are intended to be used and any usability
issues should be reported so that things can get massaged into, or replaced with, better forms.
{{< /admonition >}}

### Legacy Configuration

As part of the modernization of mapping configuration introduced in 2.0, a `legacy()` option was added to `MapperOptions` to preconfigure
the mapping options to reflect the pre-2.0 configuration style.  Part of the modernization of 2.0 also included how querying is done.
The `legacy()` method mentioned above also configured this legacy querying style.  As of 3.0, this `legacy()` option, and the querying
API associated with it, will go away.

However, it will still be possible to configure your application with the old settings, you will just have to be explicit about it.  To
update to this new configuration approach, rather than using `MappingOptions.legacy().build()` as you have perhaps been doing, simply
replace it with something like the following:

```java
    MapperOptions.builder()
        .discriminatorKey("className")
        .discriminator(DiscriminatorFunction.className())
        .collectionNaming(NamingStrategy.identity())
        .propertyNaming(NamingStrategy.identity())
```

This will preserve the older mappings used by your data while enabling the modern query API implementation.  Some users will have
date/time data stored under an older storage scheme.  Those users will also want to include the following option:

```java
    .dateStorage(DateStorage.SYSTEM_DEFAULT)
```

## Migrating to 2.0

### Versioning

Versioned updates now throw `VersionMismatchException` instead of `ConcurrentModification` exception.
This allows for more targeted catches.
For historical reasons, this new exception extends `ConcurrentModification` so that any existing catch clauses will continue to work.
However, applications should be updated to catch the new exception.
A future release will change the parent type of
`VersionMismatchException` to `RuntimeException` instead.
See [this discussion](https://github.com/MorphiaOrg/morphia/issues/982) for more details.

### Kotlin Support

Kotlin classes have worked with Morphia for years now but certain Kotlin features have started to cause problems as folks have started trying to use them in their applications.
To this end a new module has been introduced, `morphia-kotlin`, to specifically focus on these cases.
Chances are good that you won't need this module but in some cases this new module can help.
See the
[reference guide](../kotlin/) for more details.

### Nullability

The API is now explicitly decorated with `@NonNull` and `@Nullable` annotations to indicate which parameters and return values support null references.
Your IDE should give you in place hints when you run afoul of these annotations and guide you to properly handling null values.
