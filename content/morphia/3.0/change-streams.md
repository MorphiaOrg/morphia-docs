---
title: "Change Streams"
weight: 133
group: "Querying"
---

A [change stream](https://www.mongodb.com/docs/manual/changeStreams/) reports the changes made to a collection as they happen.
Change streams need a replica set or a sharded cluster.
`Datastore.watch()` opens one on the collection mapped for an entity type:

```java
try (MongoChangeStreamCursor<ChangeStreamDocument<User>> cursor = datastore.watch(User.class).cursor()) {
    ChangeStreamDocument<User> event = cursor.next();   // blocks until the next change
    User user = event.getFullDocument();
}
```

`watch()` returns the driver's `ChangeStreamIterable`, and each event is the driver's `ChangeStreamDocument`.
Morphia decodes an event's `fullDocument` and `fullDocumentBeforeChange` as the entity type, so they come back as `User` instances
here, mapped the same way a query's results are.

## Options

Set the change stream's options on the iterable before iterating it:

```java
try (MongoChangeStreamCursor<ChangeStreamDocument<User>> cursor = datastore.watch(User.class)
        .fullDocument(FullDocument.UPDATE_LOOKUP)
        .batchSize(100)
        .maxAwaitTime(5, TimeUnit.SECONDS)
        .cursor()) {
    // ...
}
```

`fullDocument()` and `fullDocumentBeforeChange()` choose whether update events carry the document and its earlier version.
`resumeAfter()`, `startAfter()` and `startAtOperationTime()` choose where the stream starts.

## Resuming

The cursor's `getResumeToken()` gives the token to resume from: the last event it returned, or a later point in the stream the server
reported after a batch.
Keep it, and pass it to `resumeAfter()` (or `startAfter()`) to pick the stream up where it left off:

```java
BsonDocument token;
try (MongoChangeStreamCursor<ChangeStreamDocument<User>> cursor = datastore.watch(User.class).cursor()) {
    process(cursor.next());
    token = cursor.getResumeToken();
}

try (MongoChangeStreamCursor<ChangeStreamDocument<User>> cursor = datastore.watch(User.class)
        .resumeAfter(token)
        .cursor()) {
    process(cursor.next());   // the next event after the one above
}
```

## Filtering events

`watch()` takes aggregation stages to run on the events after the `$changeStream` stage.
They see the events, not the stored documents, so a filter names the event's fields, such as `operationType`, or a stored field under
`fullDocument`, such as `fullDocument.name`.
Morphia sends those names as given:

```java
try (MongoChangeStreamCursor<ChangeStreamDocument<User>> cursor = datastore
        .watch(User.class, match(eq("operationType", "update")))
        .fullDocument(FullDocument.UPDATE_LOOKUP)
        .cursor()) {
    // ...
}
```

The server accepts only some stages here, such as `$match`, `$project`, `$addFields`, `$set`, `$unset`, `$replaceRoot`,
`$replaceWith` and `$redact`. See the server's [change stream docs](https://www.mongodb.com/docs/manual/changeStreams/#modify-change-stream-output)
for the full list.

## Sessions

A `MorphiaSession` opens its change streams on its session, so `session.watch(User.class)` reads within that session.
A change stream can't be opened inside a transaction.

## Watching without an entity

To watch a collection that has no mapped entity, use the `$changeStream` stage in an aggregation.
Each event comes back as a `Document`:

```java
try (MorphiaCursor<Document> cursor = datastore.aggregate(aggregationOptions().collection("orders"))
        .pipeline(changeStream())
        .iterator()) {
    Document event = cursor.next();
}
```
