---
title: "Transactions"
weight: 170
group: "Writing Data"
---

Starting with MongoDB version 4.0, multi-document transactions are now supported on replica sets.
Morphia 2.0 introduced a simple mechanism to access this functionality.
Morphia 2.0 added the methods `withTransaction(MorphiaTransaction<T> transaction)` and
`withTransaction(ClientSessionOptions options, MorphiaTransaction<T> transaction)` allowing for the execution of logic scoped to a transaction.

The API is designed to work with Java's lambda syntax for the most convenience.
In this example, let's assume we're building a shopping site.

```java
User account = datastore.withTransaction((session) -> {
    User user = new User("jimbo", "jimhalpert@dundermifflin.com");
    user.setHomeAddress(new Address("123 Paper Lane", "Scranton", "PA", "18510"));

    return session.save(user);
});
```

In this simple example, we're starting with our standard `Datastore` and calling `withTransaction()`.
The lambda we're passing in executes all with the scope of a single transaction.
You'll note the single parameter passed in is a `MorphiaSession`.
This is actually a `Datastore` but it has been bound to a session.
Any changes to be made within the transaction should be made using this
`session` reference.
Once the lambda returns, the transaction is automatically committed and the session closed.
If you need access to server session or the transaction, there are methods on `MorphiaSession` to return either of those.

## Sessions without a transaction

`withSession(..)` runs a lambda with a session but doesn't start a transaction. Use it when you need a session on its own, such as a
causally consistent session whose reads see its own earlier writes:

```java
User user = datastore.withSession(ClientSessionOptions.builder().causallyConsistent(true).build(), (session) -> {
    session.save(new User("jimbo", "jimhalpert@dundermifflin.com"));
    return session.find(User.class).filter(eq("name", "jimbo")).first();
});
```

For that guarantee to hold through a failover, also use `majority` read and write concerns, as MongoDB's
[causal consistency](https://www.mongodb.com/docs/manual/core/causal-consistency-read-write-concerns/) documentation explains.

The session closes when the lambda returns or throws. You can also start, commit and abort transactions on the session yourself
inside the lambda, if `withTransaction()`'s automatic commit and retry don't suit you. A transaction still open when the lambda ends is
aborted when the session closes.
