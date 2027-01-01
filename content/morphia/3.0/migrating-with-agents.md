---
title: "Migrating with a Coding Agent"
weight: 215
group: "Upgrading"
outputs: [html, markdown]
---

This page is written for a coding agent, such as Claude Code, Copilot or Cursor, that's moving a project from Morphia 2.x to
3.0. It doesn't replace the [OpenRewrite recipe](../migrating/#running-the-upgrade-recipe): it tells the agent to run that first,
then gives it what it needs to finish the parts a recipe can't do: changes that need judgment about the surrounding code, behavior
changes that compile without complaint, and projects that can't run the rewrite plugin.

## Using this page

Point your agent at this page and at the [migration guide](../migrating/), which holds the before and after code for every change
this page lists. Both pages are also served as plain Markdown, without the site's navigation, at
https://morphia.dev/morphia/3.0/migrating-with-agents/index.md and https://morphia.dev/morphia/3.0/migrating/index.md, and the
links between them point at those Markdown copies. Give your agent those URLs. Then ask for what you want done. For example:

> Migrate this project from Morphia 2.5 to 3.0. Follow https://morphia.dev/morphia/3.0/migrating-with-agents/index.md and the
> migration guide it links to. Run the OpenRewrite recipe first, then fix what's left. Stop and tell me before changing anything that affects
> stored data.

Work on a branch, with everything committed, so you can review the agent's changes as a diff. The rest of this page speaks to the
agent.

## Ground rules

Follow these throughout the migration. When one of them blocks a change, stop and report it rather than working around it.

- **Don't change stored data.** Don't run scripts or commands that modify a database, and don't write migrations for existing
  documents. Run tests and the application only against a disposable test database, such as one the tests start themselves or a
  local instance the user names for the purpose, since starting a datastore can create indexes, capped collections and validation
  rules. If you can't tell which database something will use, don't run it; ask. Where a change means stored documents need updating, such as [anonymous subclasses](../migrating/#anonymous-subclasses-are-stored-as-their-parent),
  describe the update in your report and leave it to the user.
- **Don't change how entities map to documents without asking.** That covers `@Entity` names and collection names,
  discriminators and discriminator keys, `@Property` names, naming strategies, the `morphia.*` mapping settings
  (`collection-naming`, `property-naming`, `discriminator`, `discriminator-key`, `date-storage`), and the UUID representation
  the `MongoClient` uses. A change to
  any of these can stop existing documents from loading, or make new ones that the old code can't read.
- **Use only public API.** Don't call anything annotated `@MorphiaInternal` or in a package named `internal`, even when it
  compiles, and don't reach removed API through reflection. If no public API does what the old code did, report it.
- **Don't guess.** When a change needs a decision you can't make from the code, such as whether an update should touch one
  document or many, leave a `TODO(morphia-3.0)` comment at the call site and list it in your report.
- **Keep the change to the migration.** Don't refactor, reformat or upgrade unrelated code and dependencies along the way.

## Before you start

1. **Check the toolchain.** Morphia 3.0 needs Java 17 or later, and the MongoDB Java driver version that `morphia-core` depends on, or a later one: remove
   any override that pins the driver to an older version. If the project
   builds with an older Java, stop and report it: moving Java versions is a separate change for the user to make.
2. **Make the 2.5 build clean.** The project should build and its tests should pass on Morphia 2.5 before you change anything. If it's
   on 2.4 or earlier, move it to the latest 2.5.x first; see [Migrating to 2.5](../migrating/#migrating-to-25). If some tests fail
   for reasons that have nothing to do with Morphia, such as needing network access, credentials or local files, record exactly
   which ones fail, and check the number of tests run and skipped too: a test framework can skip a whole suite and still report
   success. After the migration the same tests should run, with no new failures.
3. **Clear 2.5's deprecation warnings where you can.** Most APIs that 3.0 removes are deprecated in 2.5, and the deprecation
   message names the replacement. Building with `-Xlint:deprecation` (Java) or reading the compiler's warnings (Kotlin) lists them.
   Fixing them on 2.5, where the build still runs, leaves less to do after the version changes.
4. **Note how the datastore is configured.** Find where the project creates its `Datastore` and how it's configured: a
   `MapperOptions`, a `MorphiaConfig`, or a `META-INF/morphia-config.properties` file. Record the effective mapping settings listed
   under the ground rules, so you can check after the migration that they haven't changed. The settings 2.5 and 3.0 share have
   the same defaults, so a setting left at its default keeps its value; 3.0 drops `auto-import-models` and `uuid-representation`.
5. **Capture what 2.5 stores.** If the tests run against a disposable database, record what the 2.5 build leaves in it, while
   it's still on 2.5: the collections, their indexes, and a sample document from each. [Verifying the migration](#verifying-the-migration)
   compares the 3.0 build's output with this.

## Migrating

1. **Run the recipe.** Run `dev.morphia.UpgradeToMorphia30` as described in [Running the upgrade recipe](../migrating/#running-the-upgrade-recipe).
   It needs the project to compile against 2.5, so run it before changing the Morphia version. It handles Java sources, and most changes in Kotlin sources: see [Kotlin](#kotlin) for what it leaves. In a Maven build that
   adds its Kotlin directories with `build-helper-maven-plugin`, change how they're declared first, as
   [Running the upgrade recipe](../migrating/#running-the-upgrade-recipe) describes, or the recipe skips the Kotlin code.
   If the project can't run the rewrite plugin, skip this step and make its changes by hand: the catalog lists them, and a compile
   error it doesn't list goes to the [API changes table](../morphia-2.5-3.0-table/).
2. **Review what it marked.** Where the recipe finds something it can't migrate, such as an entity listener it can't convert, it
   leaves a comment of the form `/*~~(why)~~>*/` in front of the code. Search for `~~>` and handle each one using the message and
   the catalog. Other cases the recipe skips without a mark, leaving the 2.x code to fail to compile in the next step; the catalog's
   linked sections list them. Also read the recipe's diff: if it changed only the build file, or later a compile error comes from a
   usage the catalog marks *Recipe*, the recipe missed it. Make that change by hand, and say in your report which ones it missed.
3. **Change the dependencies.** Every `dev.morphia.morphia` artifact the project uses, such as `morphia-core`, `morphia-kotlin`
   or `morphia-validation`, moves to the same 3.0 version. Morphia has no BOM, so change each version where it's set: in the
   dependency, a version property, `dependencyManagement`, or a Gradle version catalog. With Maven, the recipe has already moved
   `morphia-core` if it ran. Then check that the build resolves 3.0 for all of them, for example with `mvn dependency:tree` or
   `gradle dependencies`.
4. **Compile and fix.** For each error, find the type, method or annotation in the [catalog](#change-catalog) and make the change
   its migration guide section describes. Repeat until the project compiles.
5. **Search for the rest.** Compiling doesn't find everything: some 2.x usages still compile against 3.0 but now reach internal
   API, and settings such as `morphia.codec-provider` can live in properties files, system properties or environment variables.
   Search the code and configuration for each usage the catalog lists, and handle every match you find.
6. **Go through the behavior changes.** Check each item in [Behavior changes to check](#behavior-changes-to-check) against the
   project, even though the code compiles.
7. **Verify**, as described in [Verifying the migration](#verifying-the-migration), and write your report.

## Change catalog

Each row lists what you'll find in the 2.x code, whether the recipe handles it, and the section of the migration guide with the
before and after code. *Recipe* means `UpgradeToMorphia30` makes the change, though the linked section may list cases it leaves
alone. *Mechanical* means the change follows directly from the guide. *Judgment* means you need to read the surrounding code to make
it, and the guide says what to check.

### Configuration and the datastore

| What you'll find | Kind | Where to look |
|---|---|---|
| `MapperOptions`, `MapperOptions.Builder`, `Morphia.createDatastore(client, "db")` or `createDatastore(client, "db", options)` | Recipe | [MapperOptions removed](../migrating/#mapperoptions-removed) |
| `datastore.ensureIndexes()`, `ensureCaps()`, `enableDocumentValidation()` | Recipe, then judgment: turn on the matching setting | [Removed `Datastore` methods](../migrating/#removed-datastore-methods) |
| `morphia.codec-provider` setting, `codecProvider(provider)` | Recipe for `.properties` files and the setter; mechanical for system properties, environment variables and other config sources | [Listeners and codecs](../migrating/#listeners-and-codecs) |
| `codecProvider()`, reading the setting back | Mechanical: read `codecProviders()`, which returns `Optional<List<CodecProvider>>` | [Listeners and codecs](../migrating/#listeners-and-codecs) |
| `MorphiaMapCodecProvider` | Mechanical: remove it | [Listeners and codecs](../migrating/#listeners-and-codecs) |
| `morphia.query-factory`, `queryFactory(..)`, a class implementing `QueryFactory` or extending `DefaultQueryFactory`, `MorphiaConfig.legacy()` | Judgment: custom factories aren't supported; reproduce what yours did through public API, or report it. `legacy()` still applies the legacy mapping settings but no longer switches queries to the legacy API, so its queries need the criteria changes below | [Criteria queries](../migrating/#criteria-queries) |
| `DatastoreImpl`, casts to it | Recipe changes it to `Datastore` and drops Java casts that aren't needed (a Kotlin `as` stays, as `as Datastore`); judgment for what it marks: `new DatastoreImpl(..)`, a subclass, or a method or property 2.5's `Datastore` doesn't have. Migrate those by hand to a public 3.0 replacement where one exists (see the `AdvancedDatastore` table), or report them. The marks don't cover `Datastore` methods that changed in 3.0; their own rows do | [Keys, `AdvancedDatastore` and `InsertOptions`](../migrating/#keys-advanceddatastore-and-insertoptions) |
| `MapperOptions.Builder` `autoImportModels(..)`, `cacheClassLookups(..)`, `isCacheClassLookups()`, `disableEmbeddedIndexes(..)`; `MorphiaConfig.autoImportModels(..)` | Recipe removes them; mechanical: remove them, since 3.0 has no such settings. 3.0 maps the entities in the configured `packages` when the datastore is created, which covers what `autoImportModels` did |
| `uuidRepresentation(..)`, `morphia.uuid-representation`, `Morphia.createDatastore("db", options)` without a client | Mechanical: 3.0 always takes a `MongoClient` from you, and the UUID representation is a setting of that client. Create the client with `MongoClientSettings.builder().uuidRepresentation(..)`, keeping the representation 2.5 used (`STANDARD` by default), since it decides how stored UUIDs are read. In 2.5 the setting applied only when Morphia created the client | [MapperOptions removed](../migrating/#mapperoptions-removed) |
| `MorphiaCodecProvider.getPropertyCodecProviders()` | Recipe renames it to `propertyCodecProviders()` | [Listeners and codecs](../migrating/#listeners-and-codecs) |
| `datastore.getMapper()`, `datastore.getCodecRegistry()`, `query.toDocument()` | Judgment: the recipe marks them, and 3.0 has no public replacement. Do what the code needed with public API, such as the `morphia.apply-indexes` setting for a loop that creates each entity's indexes, or report it | [Removed `Datastore` methods](../migrating/#removed-datastore-methods) |
| `AdvancedDatastore` | Mechanical | [Keys, `AdvancedDatastore` and `InsertOptions`](../migrating/#keys-advanceddatastore-and-insertoptions) |
| `datastore.startSession()`, `startSession(options)` | Judgment: use `withTransaction(..)` if the block ran one transaction it committed at the end, otherwise `withSession(..)`; check that the moved block doesn't reassign local variables, and that a `withTransaction` body is safe to run more than once | [Removed `Datastore` methods](../migrating/#removed-datastore-methods) |

### Queries

| What you'll find | Kind | Where to look |
|---|---|---|
| `datastore.createQuery(..)` | Recipe | [Queries and updates](../migrating/#queries-and-updates) |
| `datastore.find("collection", Type.class)` | Recipe | [Removed `Datastore` overloads](../migrating/#removed-datastore-overloads) |
| `query.find()`, `query.execute()` | Recipe, which renames them to `iterator()` | [Queries and updates](../migrating/#queries-and-updates) |
| Options passed when running a query: `find(options)`, `execute(options)`, `first(options)`, `iterator(options)`, `stream(options)` | Recipe moves them to `datastore.find(..)` for chains from `find()`; judgment for a query held in a variable | [Queries and updates](../migrating/#queries-and-updates) |
| `query.field(..)`, `criteria(..)`, `filter("field op", value)`, `FieldEnd`, `Criteria`, `CriteriaContainer`, `FilterOperator`, `WhereCriteria` | Mechanical | [Criteria queries](../migrating/#criteria-queries) |
| `query.search(..)` | Mechanical | [Criteria queries](../migrating/#criteria-queries) |
| `*Criteria` classes generated by the standalone critter plugin (`dev.morphia.critter`), with operators on the chain (`InvoiceCriteria.total().gt(100)`) or `String` constants (`InvoiceCriteria.id`) | Mechanical: replace each chain with the operator from `Filters` or `UpdateOperators` and the field name as a string, and remove the old plugin. Don't adopt 3.0's criteria classes as part of the migration; they are optional and experimental, so use them only if the user asks | [Critter criteria classes](../migrating/#critter-criteria-classes) |
| `query.retrieveKnownFields()` | Mechanical | [Running queries and reading ids](../migrating/#running-queries-and-reading-ids) |
| `query.keys()`, `Key`, `KeyCodec`, `createRef(..)` | Judgment: what was the key used for? A `Key<T>` field loaded nothing, while an `@Reference` field loads its target with the entity and fails if the target is missing. Ask the user before setting `lazy` or `ignoreMissing` to keep the old behavior closer | [Running queries and reading ids](../migrating/#running-queries-and-reading-ids), [Keys, `AdvancedDatastore` and `InsertOptions`](../migrating/#keys-advanceddatastore-and-insertoptions) |
| `or().add(..)`, `and().add(..)`, `nor().add(..)`, `regex(f).pattern(p)` | Recipe | [Queries and updates](../migrating/#queries-and-updates) |
| `new ArraySlice(..)`, `new Meta(..)`, `Meta.textScore()` with no arguments | Recipe | [Queries and updates](../migrating/#queries-and-updates) |
| `FindOptions.oplogReplay(..)` | Recipe: it removes the call, which 2.5 never sent to the server. Delete any it leaves, such as a call on `this.options` or Kotlin's `this`, and keep any side effect of computing the argument that the code relies on, since the recipe drops the argument with the call | [Queries and updates](../migrating/#queries-and-updates) |
| `Meta.getField()` | Judgment: the recipe renames it to `field()`, which is internal in 3.0; keep the field name in a variable of your own, or report it | [Queries and updates](../migrating/#queries-and-updates) |
| `Filters.comment(field, value)`, `Filters.jsonSchema(field, value)`, `Sort.NATURAL`, `FindOptions.hint(DBObject)`, `max(DBObject)`, `min(DBObject)`, `Type.JAVASCRIPT_WITH_SCOPE` | Mechanical | [Changed signatures](../migrating/#changed-signatures) |
| A variable declared as `LogicalFilter`, `AddToSetOperator`, `DateExpression`, `MathExpression`, `ShiftExpression` or `ArrayFilterExpression` | Mechanical: change the declared type | [Changed signatures](../migrating/#changed-signatures) |

### Updates, deletes and find-and-modify

| What you'll find | Kind | Where to look |
|---|---|---|
| `UpdateOperations`, `createUpdateOperations(..)`, `datastore.update(query, ops)` | Judgment: one document or every match? | [Updates and find-and-modify](../migrating/#updates-and-find-and-modify) |
| `datastore.findAndModify(..)`, `datastore.findAndDelete(..)` | Judgment: which document should it return? | [Updates and find-and-modify](../migrating/#updates-and-find-and-modify) |
| `query.update(..).execute()`, `query.modify(..).execute()` | Recipe, for one chain | [Queries and updates](../migrating/#queries-and-updates) |
| A variable of type `Update<T>` | Recipe retypes it to `UpdateResult`; judgment: the update now runs where it's assigned | [Queries and updates](../migrating/#queries-and-updates) |
| A variable of type `Modify<T>` | Judgment: type it as the entity, and note that the update now runs where it's assigned | [Queries and updates](../migrating/#queries-and-updates) |
| `FindAndModifyOptions` | Recipe, for `modify()`; mechanical for `findAndDelete()` | [Updates and find-and-modify](../migrating/#updates-and-find-and-modify) |
| `datastore.delete(query)` | Recipe | [Removed `Datastore` overloads](../migrating/#removed-datastore-overloads) |

### Saving and inserting

| What you'll find | Kind | Where to look |
|---|---|---|
| `InsertOptions`, `save(entity, InsertOptions)`, `save(iterable, ..)`, `merge(entity, writeConcern)` | Recipe for options created in the call; mechanical otherwise | [Removed `Datastore` overloads](../migrating/#removed-datastore-overloads), [Keys, `AdvancedDatastore` and `InsertOptions`](../migrating/#keys-advanceddatastore-and-insertoptions) |
| Getters on options classes, such as `FindOptions.getLimit()` or `InsertManyOptions.isOrdered()` | Judgment: keep the value in a variable of your own | [Options getters](../migrating/#options-getters) |
| `catch (VersionMismatchException ..)` or `catch (MongoWriteException ..)` around `save(List)` | Judgment | [List inserts and saves](../migrating/#list-inserts-and-saves) |

### Aggregations

| What you'll find | Kind | Where to look |
|---|---|---|
| Stage methods on `Aggregation`, such as `aggregation.match(..)`, `aggregation.execute(..)` | Recipe; judgment for what it marks: `execute(Target.class)` or `execute(Target.class, options)` on an aggregation held in a variable, or with options held in a variable: move the arguments to `datastore.aggregate(..)` where the aggregation is created and change the variable's type, with one variable per target type | [Aggregations](../migrating/#aggregations) |
| `Group.of(..)`, `Match.on(..)`, `Sort.on()`, `Lookup.from(..)` and the other 2.x stage factories | Recipe | [Aggregations](../migrating/#aggregations) |
| `Expressions.field(..)`, `Expressions.value(..)`, `Expressions.of()`, `StringExpressions.substr(..)`, `AccumulatorExpressions.stdDevPop(..)`, `stdDevSamp(..)` | Recipe | [Aggregations](../migrating/#aggregations) |
| `datastore.aggregate("collection")`, `new AggregationOptions()` | Recipe | [Aggregations](../migrating/#aggregations) |
| `BooleanExpressions.LogicalExpression`, `ObjectExpressions.MergeObjects`, `dev.morphia.aggregation.codecs.ExpressionCodec` | Recipe | [Aggregations](../migrating/#aggregations) |
| `createAggregation(..)`, `AggregationPipeline`, `dev.morphia.aggregation.Group`, `Accumulator`, `Projection`, `GeoNearBuilder`, `BucketOptions`, `BucketAutoOptions`, `BucketAutoOptions.Granularity` | Judgment: rewrite each stage | [The pre-2.0 aggregation pipeline](../migrating/#the-pre-20-aggregation-pipeline) |
| `new Group()`, `new Match()`, or any other constructor of a stage or `expressions.impls` class | Mechanical: use the factory | [Use the static factories instead of constructors](../migrating/#use-the-static-factories-instead-of-constructors) |
| `accumulator(..)` or `AccumulatorExpression.initArgs(..)` arguments held in a `List<Expression>`, `WindowExpressions.shift(..)` | Mechanical | [Changed signatures](../migrating/#changed-signatures) |
| `SystemVariables` constants, such as `ROOT` or `NOW` | Mechanical: the constants are `String`s, and the stage and expression methods that can use one take an `Object`, so the call compiles unchanged | [Changed signatures](../migrating/#changed-signatures) |

### Mapping and annotations

| What you'll find | Kind | Where to look |
|---|---|---|
| `@Embedded` | Recipe. Where it marks a conflict between `@Embedded` and `@Entity` values, don't pick one: list each marked type in your report with both values, since the stored documents decide which is right | [`@Embedded` removed](../migrating/#embedded-removed) |
| `MorphiaReference<T>`, `MorphiaReference.wrap(..)`, `reference.get()` | Recipe in Java; judgment for what it marks, and in Kotlin (see [Kotlin](#kotlin)). Then check each migrated field: remove `lazy` only if the user wants the references loaded with the entity, make code that reads the referenced entity's fields directly use its getters, and remove `idOnly` from a single reference that can hold a subclass of its declared type, or a collection or map that can hold entities from another collection | [`MorphiaReference` removed](../migrating/#morphiareference-removed) |
| `@NotSaved`, `@experimental.Constructor` | Recipe | [Annotations](../migrating/#annotations) |
| `@Converters`, `@Handler` | Judgment: write a codec provider | [Annotations](../migrating/#annotations) |
| `dev.morphia.utils.IndexDirection`, `IndexType`, `MapperOptions.PropertyDiscovery`, `query.internal.MorphiaCursor` | Recipe | [Moved and renamed types](../migrating/#moved-and-renamed-types) |
| `final` fields on an entity | Judgment: make them constructor parameters, or non-final on an entity with life cycle methods or `@EntityListeners` | [Final fields](../migrating/#final-fields) |
| `dev.morphia.geo.*`, `PointBuilder`, `GeoJson`, `dev.morphia.query.Shape` | Mechanical, but a `Position` takes the longitude first | [Geo types](../migrating/#geo-types) |

### Listeners

| What you'll find | Kind | Where to look |
|---|---|---|
| `EntityInterceptor`, `EntityListener` implementations | Recipe in Java; judgment for what it marks, and in Kotlin (see [Kotlin](#kotlin)) | [Entity listeners](../migrating/#entity-listeners) |
| `@EntityListeners` classes with `@PrePersist`, `@PostLoad` or other annotated methods | Recipe in Java; judgment for what it marks, and in Kotlin (see [Kotlin](#kotlin)) | [Entity listeners](../migrating/#entity-listeners) |
| `AbstractEntityInterceptor` | Mechanical | [Listeners and codecs](../migrating/#listeners-and-codecs) |
| `mapper.addInterceptor(..)`, `getInterceptors()`, `hasInterceptors()` | Judgment: register listeners in configuration | [Entity listeners](../migrating/#entity-listeners) |

### Extensions

| What you'll find | Kind | Where to look |
|---|---|---|
| `new dev.morphia.query.Sort(..)`, `new TextSearchFilter(..)`, `new CurrentDateOperator(..)`, `new MorphiaCursor(..)` | Mechanical: use the factory | [Use the static factories instead of constructors](../migrating/#use-the-static-factories-instead-of-constructors) |
| Reading values back: `ArraySlice.getLimit()`, `getSkip()`, `Sort.getField()`, `getOrder()`, `RegexFilter.pattern()`, `Filter.getValue()`, `setValue()`, `path()`, `IfNull.getDocument()`, `getReplacement()`, `getTarget()`, `ConvertType.getIdentifier()`, `CurrentDateOperator.toTarget()` | Judgment: keep the values in variables of your own | [Use the static factories instead of constructors](../migrating/#use-the-static-factories-instead-of-constructors), [Custom filters, expressions and conventions](../migrating/#custom-filters-expressions-and-conventions) |
| `ArrayExpressions.array(Expression...)` | Mechanical: use `array(Object...)` | [Use the static factories instead of constructors](../migrating/#use-the-static-factories-instead-of-constructors) |
| Any reference to a type the guide lists as now internal, such as `FieldHolder`, `ReduceExpression` or `ArrayExpression`, even where it compiles | Judgment: use the public factory or type instead, or report it | [Custom filters, expressions and conventions](../migrating/#custom-filters-expressions-and-conventions) |
| A subclass of a filter, expression or `Stage`, or a call to `encode()`, `writeNamedValue()` or `writeUnnamedValue()` | Judgment, and possibly no replacement | [Custom filters, expressions and conventions](../migrating/#custom-filters-expressions-and-conventions) |
| A `MorphiaConvention`, `addConvention(..)` | Judgment: a convention now gets the finished `EntityModel` rather than a builder, so check that each thing it did can still be done, and report what can't | [Custom filters, expressions and conventions](../migrating/#custom-filters-expressions-and-conventions) |
| A custom `DiscriminatorFunction`, `ValidationExtension`, `InstanceCreatorFactory`, `MappingValidator`; `EntityAndEmbed`, `EntityOrEmbed`, `MultipleId`, `OnEntityListenerAdapter` | Recipe for `DiscriminatorFunction`, then judgment where it marks the method; mechanical for `ValidationExtension.prePersist(..)`; no replacement for the rest, so report them | [Mapping internals](../migrating/#mapping-internals) |

If something that fails to compile isn't in the catalog, look for its type in the [API changes table](../morphia-2.5-3.0-table/) and
read the 3.0 javadoc for its replacement. If there's still no answer, report it.

### Kotlin

The recipe rewrites Kotlin sources too, and the migration guide's Java examples translate directly, with these exceptions where
the recipe leaves Kotlin code for you:

- entity listeners and `@EntityListeners` classes: the listener migrations are written and tested for Java. Check what they did
  to Kotlin classes, if anything, and make the changes [Entity listeners](../migrating/#entity-listeners) describes yourself;
- `MorphiaReference`: the recipe only marks it. Make the changes [`MorphiaReference` removed](../migrating/#morphiareference-removed)
  describes yourself;
- a `val` entity property that must become non-final (see [Final fields](../migrating/#final-fields)): change it to
  `var … private set` rather than a plain `var`. That keeps the property read-only to other code, and keeps `+=` on a mutable
  collection compiling, which a plain `var` makes ambiguous;
- a null-safe `datastore?.delete(query)`: change it to `datastore?.let { query.delete() }`, which keeps the null check;
- `merge(entity, writeConcern)` as the whole body of an expression-bodied function: give the function a block body first, as
  [Removed `Datastore` overloads](../migrating/#removed-datastore-overloads) shows;
- `returnNew(flag)` with a variable or computed flag: change it to
  `returnDocument(if (flag) ReturnDocument.AFTER else ReturnDocument.BEFORE)`;
- `ArraySlice(skip, limit)` where an argument has side effects, including a property read that could run a getter: change it to
  `ArraySlice.limit(limit).skip(skip)`, assigning the arguments to local variables first if the order they run in matters.

`morphia-kotlin` needs only its version changed.

## Behavior changes to check

These compile without errors but can change what the application does. For each one, look for the pattern in the project. Where
it's there, make the change the guide describes if it's mechanical, or add it to your report if it needs a decision.

| Change | Look for | What to check |
|---|---|---|
| [Updates default to one document](../migrating/#updates-and-find-and-modify) | Updates you moved from `datastore.update(query, ops)`, the overload without options | Each one passes `new UpdateOptions().multi(true)`. Where the 2.x call passed `UpdateOptions`, keep its `multi` setting as it was |
| [`modify()` returns the old document](../migrating/#updates-and-find-and-modify) | Calls you moved from `datastore.findAndModify(query, ops)`, the overload without options | Each one passes `returnDocument(ReturnDocument.AFTER)`. Where the 2.x call passed options, keep the document they asked for |
| [Indexes, caps and validation aren't applied for you](../migrating/#removed-datastore-methods) | `ensureIndexes()`, `ensureCaps()` or `enableDocumentValidation()` calls the recipe removed: find them in its diff, since they're gone from the code | The matching `morphia.apply-*` setting is on, and every entity they covered is mapped when the datastore is created, since that's when the settings apply |
| [Write concerns from `@Entity`](../migrating/#write-concerns-from-entity) | `@Entity(concern = ..)`; `query.update(options, ..)` or `merge(..)` with a write concern on the options | Default writes to those entities now use the entity's concern, not `ACKNOWLEDGED`; an update's options now apply their write concern; an unacknowledged `merge` returns the entity passed in. Tell the user which apply |
| [Exceptions from `merge()`](../migrating/#exceptions-from-merge) | `merge(..)` on a `Datastore` inside a `try` that catches `MappingException`, there or in a caller, and tests expecting `MappingException` or the text "Could not get id" from it, or the text "The entity to be replaced has no ID" from `replace(..)` | `merge` now throws `NotMappableException` for a class that isn't mapped and `MissingIdException` for an entity without an id. Neither extends `MappingException`, so catch them instead, or as well if the `try` covers other calls that throw it |
| [Exceptions from `refresh()`](../migrating/#exceptions-from-refresh) | `refresh(..)` on a `Datastore` inside a `try` that catches `NoSuchElementException`, there or in a caller, and tests expecting it | `refresh` now throws `DocumentNotFoundException` for a missing document and `MissingIdException` for an entity without an id. Catch `DocumentNotFoundException` where the code caught `NoSuchElementException` |
| [Anonymous subclasses are stored as their parent](../migrating/#anonymous-subclasses-are-stored-as-their-parent) | `new SomeEntity() {` saved through a `Datastore` | Stored documents may need their discriminator fixed: report the update, don't run it |
| [List inserts and saves](../migrating/#list-inserts-and-saves) | `insert(List)` or `save(List)`, with any `catch` blocks around them, code reading `getWriteErrors()` indexes, and `ordered(false)` | `catch` blocks expect `MorphiaBulkWriteException` where 3.0 throws it; indexes refer to the list passed in; outside a transaction, code doesn't rely on writes stopping at the first failure with `ordered(false)`; inside one, a write error still stops the list and aborts the transaction, and entities not listed as failed or unprocessed are stored only if the transaction commits, so code mustn't treat them as saved or retry only the failed ones; and code doesn't rely on a failed entity keeping its generated id or version bump |
| [Untyped values and discriminator keys](../migrating/#untyped-values-and-per-entity-discriminator-keys) | `@Entity(discriminatorKey = ..)` anywhere in the project, and fields of type `Object`, `List<Object>` or `Map<String, Object>` in any entity | Values that held such an entity now load as the entity rather than a `Document`, so code reading those fields, such as casts to `Document`, still works; plain documents in them can't be mistaken for the entity |
| [Null discriminators](../migrating/#null-discriminators) | Entities with `@PreLoad` or `@PostLoad` methods or `@EntityListeners` for those events, or any global `EntityInterceptor` or `EntityListener`, in the 2.x code; and, if you can query the data, documents of those entities matching `{_t: {$type: "null"}}`, using the project's discriminator keys, and the same check on the path to each embedded document's discriminator, such as `address._t` | For the entities those listeners applied to, such documents loaded in 2.x and now throw `CodecConfigurationException`; for any other entity they already threw. Stored documents may need their discriminator removed or set: report the update, don't run it |
| [Dates stored as another type](../migrating/#dates-stored-as-another-type) | `Date`, `LocalDate` and `LocalDateTime` properties, and lists and maps of `Date`, in entities with `@PreLoad` or `@PostLoad` methods or `@EntityListeners` for those events, or in any entity if there is a global `EntityInterceptor` or `EntityListener`, in the 2.x code, including the objects embedded in those entities; and, if you can query the data, documents where such a property matches `{$type: ["long", "double", "string"]}`, checking a map by the path to each entry, such as `visitsByCity.paris` | 2.x converted these values to dates. In 3.0 a double or string fails to load, as does a 64-bit integer for a `LocalDate`; a list or map loads without an error but holds the stored `Long`, `Double` or `String`, so code using its values as `Date` throws `ClassCastException`. Stored documents may need converting: report the update, don't run it |
| [`@PreLoad` on constructor-created entities](../life-cycle-methods/#entities-created-through-a-constructor) | Global listeners implementing `PreLoadListener`, or `EntityListener` implementations the recipe migrated to it, that apply to entities created through a constructor, such as records. Such entities can't have their own life cycle methods or `@EntityListeners` in 3.0 | The listener now runs after the entity's properties are decoded, and changes it makes to the `Document` no longer reach the entity. Report any listener that rewrites the `Document` for such an entity: its transformation is lost |
| [Final fields](../migrating/#final-fields) | `final` entity properties, `morphia.ignore-finals` | Final properties are constructor parameters, except on entities with life cycle methods or `@EntityListeners`, which are created through their no-argument constructor and need non-final properties; with `ignore-finals`, final properties are no longer loaded |
| Field order in stored documents | Code or tests that compare whole stored documents, including embedded ones, as text or with order-sensitive equality | 3.0 writes a subclass's own fields before the ones it inherits, where 2.5 wrote the inherited ones first. Queries and loading aren't affected |
| [Whole numbers in commands](../migrating/#whole-numbers-in-generated-commands) | Tests or command listeners that inspect generated BSON | Assertions accept an Int32 where they expected an Int64 |
| [Flags on regex patterns](../migrating/#flags-on-regex-patterns) | `Pattern.compile(..)` with flags, such as `Pattern.CASE_INSENSITIVE`, passed to `Filters.regex(field, pattern)` or to `pattern(..)` on `regexMatch`, `regexFind` or `regexFindAll` | The flags are now sent as regex options where 2.x dropped them, so the query can match more documents: report each one. With any flag other than `CASE_INSENSITIVE`, `MULTILINE`, `DOTALL`, `COMMENTS` or `UNICODE_CASE`, the call now throws `IllegalArgumentException` where 2.x ignored the flag: remove the flag or move it into the pattern's text, such as `Pattern.quote(..)` for `LITERAL`, and report it. Option letters passed to `options(..)` on those filters and expressions are checked the same way: any letter other than `i`, `m`, `s`, `x` or `u` now throws `IllegalArgumentException` in Morphia, where 2.x sent it and the server failed with error 51108. Only flags passed to `Pattern.compile` are sent and checked; flags written inside the regex, such as `(?i)`, stay in its text as in 2.x |
| [Filters on the same field](../migrating/#filters-on-the-same-field) | Two or more filters on one field in the same query, `match(..)`, `geoNear(..).query(..)`, `graphLookup(..).restrict(..)` or `elemMatch(..)`, including filters added by separate `filter(..)` calls, often in helper methods or conditionally, and a native query passed to `find(..)` that uses a field also filtered on | All of the filters now apply, where in 2.x before 2.5.4 and 2.4.22 a later one could replace an earlier one, so the query or stage can match fewer documents, and an update or delete using it can change fewer: report each one. Code already on 2.5.4 or 2.4.22 sees no change. If the code relied on the last filter winning, keep only that filter |
| [Repeated update operators](../migrating/#repeated-update-operators) | One `update(..)` or `modify(..)` that uses the same operator twice on a field, by its Java or stored name, or `set(entity)` with a `set` of one of the entity's fields. Check lists of operators built conditionally or in helper methods, and updates you moved from `UpdateOperations`, where a later call replaced an earlier one | It now throws `ValidationException` where 2.x sent only the last one: to preserve what 2.x did, keep only the last value for the repeated field, along with any other fields the earlier operator sets, and report each one, since the dropped value may have been a bug. The exception is document values passed to `pull(field, value)` on one field, which 2.5.4 and 2.4.22 all applied, together with the last `pullAll` on that field: combine those into one `pullAll(..)`. With `set(entity)`, follow the guide: in 2.x a `set` of a field could replace the whole entity. `and`, `or` and `xor` on one field don't throw: all are now applied where 2.x sent only the last, so report those too |
| [Negated filters](../migrating/#negated-filters) | `.not()` on `mod(..)`, `box(..)`, `center(..)`, `centerSphere(..)`, `polygon(..)`, `geoWithin(..)`, `and(..)`, `or(..)` or `nor(..)`, including on a filter kept in a variable | 2.x ignored the `not()`, and 3.0 applies it, so the query matches the documents it used to leave out, and an update or delete using it changes those instead: report each one. Removing the `not()` keeps what 2.x did |
| [Filters in `arrayFilter()`](../migrating/#filters-in-arrayfilter) | `arrayFilter(..)` given `exists(..)`, with or without `not()`, or a `regex(..)` with options or a flagged `Pattern` | `exists` matched the opposite elements in 2.x, and regex options were dropped. Both now work as in a query, so the update can change different elements: report each one, and undo an `exists` that was reversed to work around 2.x |
| [Documents in `eq()`](../migrating/#documents-in-eq) | `eq(..)` given a value stored as a document: a `Document`, `BasicDBObject`, `Map`, `BsonDocument` or embedded entity, built in place or passed in, especially a document whose keys start with `$` | 2.x before 2.5.4 and 2.4.22 ran any operators in the document, and 3.0 compares with it, as 2.5.4 and 2.4.22 do. Where the code built a document of operators on purpose, replace the `eq` with the matching filter, such as `gt(..)` for `$gt`, and report each one. Where the document comes from user input, report that 2.x let the caller choose the operator. Tests that compare query documents expect `{$eq: ..}` around a document value |
| [Documents in `pull()`](../migrating/#documents-in-pull) | `pull(field, value)`, or the 2.x `UpdateOperations.removeAll(field, value)` moved to it, given a value stored as a document: a `Document`, `BasicDBObject`, `Map`, `BsonDocument` or embedded entity, built in place or passed in | 2.x before 2.5.4 and 2.4.22 read the document as a condition, and `removeAll(field, value)` does in every 2.x release; 3.0 removes only elements exactly equal to it, field order included. Where the document names only some of an element's fields, or holds operators such as `$gt`, replace it with filters, such as `pull("items", eq("name", "x"))` or `pull("scores", gt(4))`, and report each one. Where it's a whole element, check that stored elements have the same fields in the same order, which 2.5 may not have written for a subclass entity. Where the document comes from user input, report that 2.x let the caller choose the condition. It's now sent as `$pullAll`, so another document pull or a `pullAll` on the same field in one update throws `ValidationException`, and a filter pull on that field is rejected by the server: combine them. Tests that compare update documents expect `$pullAll` for a document value |
| [Field names in aggregation filters](../migrating/#field-names-in-aggregation-filters) | `datastore.aggregate(SomeEntity.class)` pipelines with `match(..)`, `geoNear(..).query(..)`, `vectorSearch(..)` or fusion stages before any `$group`, `$project` or other shape-changing stage | Their filters, not only a first `$match`'s `$eq` ones, are now mapped to stored names, except inside `$elemMatch`: remove any workaround for those mapped filters matching nothing, and keep stored names inside `$elemMatch`. A filter on a path through a `@Reference` property, such as `gt("author.age", 40)`, now throws `ValidationException`, unless a `$lookup` wrote the referenced documents over the property first, in which case it's sent as written: report each one that throws |
| [Order of discriminators in queries](../migrating/#order-of-discriminators-in-queries) | Tests that compare query documents as text | Assertions don't depend on the order of `$in` values |
| [Find options in `explain()`](../migrating/#find-options-in-explain) | `query.explain()` on a query created with `FindOptions` that set a sort, limit, skip, projection or hint | Code or tests that read the explain output expect the plan for the find with those options, not for the bare filter |
| [Listeners are fixed at startup](../migrating/#entity-listeners) | Listeners added after the datastore is created | They're registered in configuration instead |

## Verifying the migration

1. Build the project and run all of its tests. Fix failures caused by the migration; report any you can't trace to it.
2. Compare the effective mapping settings with the ones you noted before starting. They should match unless the user approved a
   change.
3. Search the code for anything you couldn't migrate, including your `TODO(morphia-3.0)` comments and any `~~>` markers the
   recipe left.
4. If the tests run against a disposable MongoDB instance, compare the indexes and a sample of stored documents for each collection
   with what the 2.5 build produced: field names, discriminator values and `_id` types should be unchanged.
5. Check references. Where you replaced a `Key<T>` with an `@Reference` field, the stored form should still be a DBRef (`$ref` and
   `$id`), unless the user chose `idOnly = true`, and documents saved by the 2.5 build should still load. A `Key<T>` never loaded
   its target, but an `@Reference` loads it with the entity unless it's `lazy`, and fails on a missing target unless it's
   `ignoreMissing`. Test loading a document whose referenced target doesn't exist, and report the extra queries and any failures
   to the user rather than choosing `lazy` or `ignoreMissing` yourself.

## Reporting

End with a report for the user that lists:

- what the recipe changed and what you changed by hand, by area;
- each judgment call you made, and why;
- each behavior change from the table above that applies to the project, and what you did about it;
- anything you couldn't migrate, with its location and the reason;
- any stored data that needs updating, with the command the user would run, which you haven't run.
