---
title: "Getting Started"
weight: 10
---

# Getting Started

The recommended way to get started using Morphia in your project is with a dependency management system such as maven or gradle.
To use Morphia using either build tool, you will need to update your build configuration with the following information.

```xml
<dependencies>
    <dependency>
        <groupId>dev.morphia.morphia</groupId>
        <artifactId>morphia-core</artifactId>
        <version>2.5.2</version>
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
    compile 'dev.morphia.morphia:morphia-core:2.5.2'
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
Morphia 2.0 requires Java 11 or greater. Morphia is actively tested on server versions 6 and above. Older server versions are not
tested but, generally, **should** work though no guarantees are made. Morphia 2.5 and beyond requires a minimum driver version of 5.0.
{{< /admonition >}}

{{< admonition type="note" title="Supported versions" >}}
As of the 3.0.0 release, Morphia supports the 2.5.x and 3.0.x lines. 2.4.x and older are no longer supported. See
[Supported Versions](issues-help/#supported-versions).
{{< /admonition >}}
