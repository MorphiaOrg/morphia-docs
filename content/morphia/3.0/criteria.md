---
title: "Criteria Classes"
weight: 125
group: "Querying"
---

{{< admonition type="note" title="Experimental" >}}
Criteria classes are an experimental feature. The generated classes and the `PropertyPath` types they return can change, or be
withdrawn, in any release.
{{< /admonition >}}

A field name in a query is a string, and a string doesn't change when the property it names is renamed. Criteria classes give you
the field name from a chain of calls that reads like the dotted path, written with your entities' Java (or Kotlin) property names:

```java
datastore.find(Invoice.class, new FindOptions().sort(ascending(InvoiceCriteria.orderDate().path())))
         .filter(eq(InvoiceCriteria.addresses().city().path(), "Chicago"))
         .iterator();
```

Criteria classes are optional. Nothing in Morphia requires them, field-name strings work everywhere they always have, and you
can use them for some paths and plain strings for others.

The classes are generated while your entities compile. Rename or remove a property and every use of its accessor stops compiling.
`path()` returns a plain `String`, so it goes anywhere Morphia takes a field name: filters, updates, sorts, projections, index
definitions built in code, and aggregation stages and expressions.

## Setup

The generator is an annotation processor in the `morphia-critter` artifact. List it under the compiler's annotation processor path:

```xml
<plugin>
    <groupId>org.apache.maven.plugins</groupId>
    <artifactId>maven-compiler-plugin</artifactId>
    <configuration>
        <annotationProcessorPaths>
            <path>
                <groupId>dev.morphia.morphia</groupId>
                <artifactId>morphia-critter</artifactId>
                <version>${morphia.version}</version>
            </path>
        </annotationProcessorPaths>
    </configuration>
</plugin>
```

This is separate from the [Maven plugin](../maven-plugin/) that generates entity models. You can use either without the other.

Every mapped type gets a class named `<Entity>Criteria` in the entity's own package, including abstract entities, mapped interfaces
and `@ExternalEntity` stand-ins. A nested class `Outer.Inner` gets `Outer_InnerCriteria`. Test entities get theirs when the test
sources compile.

## Building a path

Given these entities:

```java
@Entity
class Invoice {
    @Id ObjectId id;
    LocalDateTime orderDate;
    @Reference Person person;
    List<Address> addresses;
    Map<String, Address> sites;
    List<String> tags;
}

@Entity
class Address {
    @Property("c") String city;
}
```

each property is a method named for the property, and the chain follows the document's structure:

| Chain | `path()` |
|---|---|
| `InvoiceCriteria.id()` | `_id` |
| `InvoiceCriteria.orderDate()` | `orderDate` |
| `InvoiceCriteria.addresses()` | `addresses` |
| `InvoiceCriteria.addresses().city()` | `addresses.c` |
| `InvoiceCriteria.addresses().at(0).city()` | `addresses.0.c` |
| `InvoiceCriteria.addresses().matched().city()` | `addresses.$.c` |
| `InvoiceCriteria.addresses().each().city()` | `addresses.$[].c` |
| `InvoiceCriteria.addresses().filtered("a").city()` | `addresses.$[a].c` |
| `InvoiceCriteria.sites().key("hq").city()` | `sites.hq.c` |
| `InvoiceCriteria.tags().at(0)` | `tags.0` |
| `AddressCriteria.city()` | `c` |

* A property whose type is another mapped type continues the chain with that type's properties.
* A collection or array of a mapped type continues straight to the element's properties, the way MongoDB reads `addresses.c`.
  `at(index)`, `matched()`, `each()` and `filtered(identifier)` add an index or one of the positional operators first.
  `each()` and `filtered(..)` only mean something in an update. `matched()` does in an update, and in a projection when it ends
  the path: `InvoiceCriteria.addresses().matched().path()` projects the array element the query matched.
* A map needs `key(..)` before the chain can continue.
* Only one level of collection or map is followed. A `List<List<Address>>` or `Map<String, List<Address>>` ends the chain.
* A `@Reference` property ends the chain: MongoDB can't query through a reference.
* Properties inherited from superclasses appear on each subclass's criteria class.
* A property whose type is a mapped type from another module continues the chain only if that module was built with the
  processor too, so that its criteria class is on the classpath. Otherwise the property ends the chain.
* A property whose type an `@ExternalEntity` stand-in describes continues with the stand-in's properties, when exactly one
  stand-in for that type is compiled in the same module.

A filter nested in `elemMatch` names fields relative to the array's elements, so it uses the element type's own class:

```java
elemMatch(InvoiceCriteria.addresses().path(), eq(AddressCriteria.city().path(), "Chicago"))
```

Every step of a chain is a `PropertyPath`, whose `toString()` is its path, so a field reference in an aggregation expression can be
written as `"$" + InvoiceCriteria.orderDate()`.

## Stored names

The accessors use your property names; the strings are the names stored in the database. The generator works them out the way
Morphia does when it maps the entity: `_id` for the id property, the name given by `@Property`, `@Reference` or `@Version`,
otherwise the configured naming strategy applied to the property name.

The naming strategy and the property discovery mode are the two settings the build needs to know. It reads them from your module's
`META-INF/morphia-config.properties`, the same file Morphia reads at runtime, and each can be overridden with a compiler option:

| Setting | In `morphia-config.properties` | As a compiler option |
|---|---|---|
| Naming strategy | `morphia.property-naming` | `-Amorphia.propertyNaming=snakeCase` |
| Property discovery | `morphia.property-discovery` | `-Amorphia.propertyDiscovery=methods` |

The compiler prints a note saying which values it used and where they came from. Settings made any other way aren't visible to
the build: in code, in system properties or environment variables, or through a configuration profile (a `%dev.`-prefixed key,
or a profile's own file). If you set the naming strategy or the discovery mode in one of those ways, pass it as the compiler
option as well. A custom `NamingStrategy` class has to be on the annotation processor path, already compiled.

With no naming strategy configured, names are left as they are, which is Morphia's default.

A property stored under a name that is all digits, such as `@Property("0")`, fails the build: in a path, MongoDB reads such a
name as an array index.

## Reserved names

An accessor can't take a name the path classes already use, or a Java keyword. Such a property gets an underscore suffix:
a property named `path` is `InvoiceCriteria.path_()`, and one named `default` is `default_()`. If the entity also has a property
of the suffixed name (`path` and `path_`), the build fails. The reserved names are `path`,
`matched`, `each`, the no-argument methods of `Object` (`toString`, `hashCode`, `getClass`, ...) and a few held back for later use
(`exists`, `unset`, `inc`, `dec`, `pop`, `currentDate`).

## Kotlin

Kotlin entities go through the same processor with [kapt](https://kotlinlang.org/docs/kapt.html). The generated classes are Java,
and Kotlin code calls them as they are:

```xml
<plugin>
    <groupId>org.jetbrains.kotlin</groupId>
    <artifactId>kotlin-maven-plugin</artifactId>
    <executions>
        <execution>
            <id>kapt</id>
            <goals>
                <goal>kapt</goal>
            </goals>
            <configuration>
                <sourceDirs>
                    <sourceDir>src/main/kotlin</sourceDir>
                    <sourceDir>src/main/java</sourceDir>
                </sourceDirs>
                <annotationProcessorPaths>
                    <annotationProcessorPath>
                        <groupId>dev.morphia.morphia</groupId>
                        <artifactId>morphia-critter</artifactId>
                        <version>${morphia.version}</version>
                    </annotationProcessorPath>
                </annotationProcessorPaths>
                <!-- only if your configuration sets a naming strategy; it has to be the same one -->
                <annotationProcessorArgs>
                    <arg>morphia.propertyNaming=snakeCase</arg>
                </annotationProcessorArgs>
            </configuration>
        </execution>
    </executions>
</plugin>
```

Three things differ from a Java project:

* kapt runs before Maven copies resources, so it doesn't see `morphia-config.properties`. If that file sets a naming strategy or
  the discovery mode, pass the same values as `annotationProcessorArgs`.
* A property whose name isn't a legal Java identifier (`` `default` ``, `` `first-name` ``) gets no accessor: kapt doesn't show
  such a field to annotation processors. Under method discovery its getter and setter are still seen when their names are legal,
  so `` `default` `` gets `default_()`.
* Test entities need a `test-kapt` execution of their own, configured the same way with the test source directories.

In a module with both Kotlin and Java sources, kapt processes both, so turn the Java compiler's own annotation processing off
(`<proc>none</proc>` on `maven-compiler-plugin`).

## What isn't generated

* Operators. A chain ends in a path; pass it to `Filters`, `UpdateOperators` and the rest as you would a string.
* Constants. An annotation such as `@Index` needs a compile-time constant, which a method call isn't.
* Paths through a `@Reference`, or through more than one level of collection or map.
