---
title: "Getting Started"
weight: 10
---

{{< admonition type="warning" title="2.4.x is no longer supported" >}}
As of the 3.0.0 release, Morphia supports only the 2.5.x and 3.0.x lines. Upgrade to [2.5](../2.5/migrating/#migrating-to-25), the
smaller step since it's mostly a driver upgrade, or to [3.0](../3.0/migrating/). See [Supported Versions](issues-help/#supported-versions).
{{< /admonition >}}

The recommended way to get started using Morphia in your project is with a dependency management system such as maven or gradle.
To use Morphia using either build tool, you will need to update your build configuration with the following information.

```xml
<dependencies>
    <dependency>
        <groupId>dev.morphia.morphia</groupId>
        <artifactId>morphia-core</artifactId>
        <version>2.4.20</version>
    </dependency>
</dependencies>
```

If you want to use a `-SNAPSHOT` build you will need to add the appropriate repository information to your pom:

```xml
<repositories>
    <repository>
        <id>sonatype-snapshots</id>
        <url>https://oss.sonatype.org/content/repositories/snapshots</url>
        <snapshots>
            <enabled>true</enabled>
        </snapshots>
    </repository>
</repositories>
```

Gradle users can use the following dependency declaration:

```groovy
dependencies {
    compile 'dev.morphia.morphia:morphia-core:2.4.20'
}
```

To use `-SNAPSHOT` builds, an additional repository will be needed:

```groovy
repositories {
    maven {
        url 'https://oss.sonatype.org/content/repositories/snapshots'
    }
}
```


{{< admonition type="note" title="Note" >}}
Morphia 2.0 requires Java 11 or greater.
Morphia has been tested on mongodb servers as old as 3.6.15 up through the most recent builds.
Morphia will likely work on older servers versions, but those remain untested and no guarantees are made.
{{< /admonition >}}
