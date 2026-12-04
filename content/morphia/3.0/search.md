---
title: "Atlas Search and Vector Search"
weight: 132
group: "Querying"
---

{{< admonition type="warning" title="Experimental" >}}
This API is new in 3.0 and is experimental. It is likely to shift a bit in later 3.x releases as it sees usage and feedback from the
community. The classes covered here are marked experimental in the [javadoc](../javadoc/dev/morphia/aggregation/stages/package-summary.html).
{{< /admonition >}}

[MongoDB Search](https://www.mongodb.com/docs/atlas/atlas-search/) (full-text search) and
[MongoDB Vector Search](https://www.mongodb.com/docs/atlas/atlas-vector-search/vector-search-overview/) (nearest-neighbor search over
embeddings) run in a separate search process, `mongot`, next to the database server. Morphia 3.0 adds aggregation stages for vector
search, for listing search indexes, and for combining the results of several searches. They run through the same
[aggregation API](../aggregations/) as any other stage. The classic `$text` index, which a plain `mongod` supports, is covered in
[Text Searches](../text-searches/).

## What you need

The search stages need a deployment with `mongot`:

- [MongoDB Atlas](https://www.mongodb.com/atlas), or
- for development and tests, a local Atlas deployment: the [`mongodb/mongodb-atlas-local`](https://hub.docker.com/r/mongodb/mongodb-atlas-local)
  Docker image, or the Atlas CLI's `atlas deployments setup --type local`.

A plain `mongod` rejects `$vectorSearch` and `$listSearchIndexes`. The score-combining stages, `$score`, `$scoreFusion` and
`$rankFusion`, run on a plain server of a recent enough version, as long as their input pipelines don't use a search stage. The
server versions each stage needs are listed in [Stages](#stages).

## Search indexes

Search indexes aren't regular MongoDB indexes, and Morphia's `@Indexes` annotation doesn't create them. Create them through the
driver, on the collection `Datastore.getCollection` returns. An index refers to fields by their stored names: an entity field mapped
with `@Property("plot_embedding")` is indexed as `plot_embedding`.

Take this entity:

```java
@Entity("films")
public class Film {
    @Id
    private ObjectId id;
    private String title;
    @Property("release_year")
    private int year;
    @Property("plot_embedding")
    private List<Double> plotEmbedding;
}
```

A vector search index over its embeddings, which can also filter on the release year, looks like this:

```java
datastore.getCollection(Film.class).createSearchIndexes(List.of(new SearchIndexModel("plot_vectors",
        new Document("fields", List.of(
                new Document("type", "vector")
                        .append("path", "plot_embedding")
                        .append("numDimensions", 3)
                        .append("similarity", "cosine"),
                new Document("type", "filter").append("path", "release_year"))),
        SearchIndexType.vectorSearch())));
```

Two things differ from regular indexes:

- **Indexes build asynchronously.** `createSearchIndexes` returns before the index can be queried, and the collection must exist
  before you create it. Poll the index list until the index reports `queryable: true` before relying on it.
- **Writes show up after a short delay.** `mongot` follows the collection through a change stream, so a document you just saved
  appears in search results a moment later, typically under a second on a local deployment.

## Stages

| Stage | Morphia | Needs | What it does |
|-------|---------|-------|--------------|
| [$vectorSearch](https://www.mongodb.com/docs/atlas/atlas-vector-search/vector-search-stage/) | `VectorSearch.vectorSearch(..)` | `mongot`, server 6.0.11, or 7.0.2 in the 7.0 series | Nearest-neighbor search over a vector index |
| [$listSearchIndexes](https://www.mongodb.com/docs/manual/reference/operator/aggregation/listSearchIndexes/) | `ListSearchIndexes.listSearchIndexes()` | `mongot`, server 6.0.7 or 7.0 | Lists the collection's search indexes |
| [$score](https://www.mongodb.com/docs/manual/reference/operator/aggregation/score/) | `Score.score(..)` | server 8.2 | Scores each document with an expression |
| [$scoreFusion](https://www.mongodb.com/docs/manual/reference/operator/aggregation/scoreFusion/) | `ScoreFusion.scoreFusion(..)` | server 8.2 | Combines the scores of several input pipelines |
| [$rankFusion](https://www.mongodb.com/docs/manual/reference/operator/aggregation/rankFusion/) | `RankFusion.rankFusion()` | server 8.0 (8.1 for a self-managed server without a feature flag) | Combines the rankings of several input pipelines |

### $vectorSearch

`vectorSearch(index, path, limit)` names the vector search index, the vector field it searches, and the number of results. It must
be the first stage of its pipeline. Give the query as a vector of numbers:

```java
List<Film> films = datastore.aggregate(Film.class)
        .pipeline(vectorSearch("plot_vectors", "plot_embedding", 2)
                .queryVector(0.9, 0.1, 0.0)
                .numCandidates(10))
        .toList();
```

or as a driver `BinaryVector`, which needs driver 5.3 or later:

```java
vectorSearch("plot_vectors", "plot_embedding", 2)
        .queryVector(BinaryVector.floatVector(new float[] { 0.9f, 0.1f, 0f }))
        .numCandidates(10)
```

- **Approximate or exact.** By default the search is approximate (ANN): `numCandidates` sets how many neighbors it considers, at
  least the limit and at most 10,000. `exact(true)` runs an exact nearest-neighbor (ENN) search instead, and doesn't take
  `numCandidates`. Exact search needs server 6.0.16, 7.0.10, 7.3.2 or later.
- **Filters use the entity's field names.** `filter(..)` takes the same [filters](../query-filters/) as a query, and Morphia maps
  their field names: `filter(gte("year", 2000))` filters on `release_year`. Every field a filter uses must be indexed as a `filter`
  field, as `release_year` is above. For an index over nested documents (`nestedRoot`), `parentFilter(..)` filters on the
  top-level fields the same way.
- **`path` is the stored name.** Unlike the filters, the `path` you pass to `vectorSearch` is used as given, so it must be the stored
  field name: `plot_embedding`, not `plotEmbedding`.
- **Text queries.** For a field whose index embeds values automatically, `query(String)` passes text instead of a vector, and
  `model(..)` picks the embedding model.

### $listSearchIndexes

`listSearchIndexes()` lists every search index of the aggregation's collection. `name(..)` or `id(..)` narrows it to one index. The
results are documents, so ask for them as `Document`:

```java
List<Document> indexes = datastore.aggregate(Film.class, Document.class)
        .pipeline(listSearchIndexes().name("plot_vectors"))
        .toList();
```

Each document holds the index's `name`, `type`, `status` and `queryable` flag, among other fields.

### Combining searches: $rankFusion, $scoreFusion and $score

`$rankFusion` and `$scoreFusion` run several named input pipelines against the collection and merge their results, so each document
appears once. Each input pipeline may only select and order documents (`$match`, `$search`, `$vectorSearch`, `$geoNear`, `$sort`,
`$skip`, `$limit`), with `$sample` also allowed in `$rankFusion` and `$score` in `$scoreFusion`.

- **`$rankFusion`** combines the inputs' rankings with reciprocal rank fusion. Each input must be ranked: it starts with
  `$vectorSearch`, `$search` or `$geoNear`, or contains a `$sort`. `weight(name, weight)` makes one input count more than the others.
- **`$scoreFusion`** combines the inputs' scores. Each input must be scored: it starts with `$vectorSearch`, `$search` or a `$text`
  `$match`, or contains a `$score` stage. `scoreFusion(normalization)` sets how scores are normalized first (`NONE`, `SIGMOID` or
  `MIN_MAX_SCALER`). The scores are averaged, weighted with `weight(name, weight)`, unless `expression(..)` combines them, with each
  input's score available as a variable named after it.
- **`$score`** gives each document a score computed from an expression, so a pipeline without a search stage can feed
  `$scoreFusion`.

Morphia maps the field names in the filters of an input pipeline's `$match`, `$vectorSearch` and `$geoNear` stages, as it does at
the top of a pipeline. Other field names, such as `$sort` keys and the expressions `$score` takes, are used as given, so use the
stored names there: `sort().descending("release_year")`.

For example, this ranks films by how close their plot is to a query vector, and also by how recent they are, with the plot counting
twice as much:

```java
List<Film> films = datastore.aggregate(Film.class)
        .pipeline(rankFusion()
                .pipeline("plot", vectorSearch("plot_vectors", "plot_embedding", 20)
                        .queryVector(0.9, 0.1, 0.0)
                        .numCandidates(100))
                .pipeline("recent", match(gte("year", 2000)), sort().descending("release_year"), limit(20))
                .weight("plot", 2))
        .toList();
```

Both stages store each document's combined score in its `score` metadata. Read it with `meta(SCORE)`:

```java
List<Document> scored = datastore.aggregate(Film.class, Document.class)
        .pipeline(scoreFusion(NONE)
                        .pipeline("a", match(gte("year", 1990)), score("$release_year"))
                        .pipeline("b", match(gte("year", 2000)), score(multiply("$release_year", 2)))
                        .expression(sum(multiply("$$a", 10), "$$b")),
                project().include("title").include("score", meta(SCORE)))
        .toList();
```

`score(..)` takes an [aggregation expression](../aggregation-expressions/), which refers to fields by their stored names, such as
`$release_year`.

## Further reading

- [MongoDB Search](https://www.mongodb.com/docs/atlas/atlas-search/) and
  [Vector Search](https://www.mongodb.com/docs/atlas/atlas-vector-search/vector-search-overview/) in the MongoDB manual
- [Creating a local Atlas deployment](https://www.mongodb.com/docs/atlas/cli/current/atlas-cli-deploy-local/)
- The stage classes' [javadoc](../javadoc/dev/morphia/aggregation/stages/package-summary.html)
