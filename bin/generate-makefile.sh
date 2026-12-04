#!/usr/bin/env bash

cat << EOF > Makefile-javadoc
M2_PATH=~/.m2/repository/dev/morphia/morphia

EOF

DOCS=""
OPERATORS=""
while read -r VERSION
do
  if [[ $VERSION != 1.* ]]
  then
    ARTIFACT=morphia-core
  else
    ARTIFACT=core
  fi
  FOLDER=$( echo $VERSION | cut -d. -f-2 )

  if [ "${VERSION/-SNAPSHOT/}" != "${VERSION}" ]
  then
    REPO="https://central.sonatype.com/repository/maven-snapshots/"
    PHONY=".PHONY"
  else
    REPO=https://repo1.maven.org/maven2
    PHONY=""
  fi

  echo "\$(M2_PATH)/${ARTIFACT}/${VERSION}/${ARTIFACT}-${VERSION}-javadoc.jar: ${PHONY}
	@echo Fetching artifacts for ${VERSION}
	@mvn -q -U dependency:get -Dartifact=dev.morphia.morphia:${ARTIFACT}:${VERSION}:jar:javadoc \\
	  -DremoteRepositories=${REPO} -Dtransitive=false

build/javadoc/morphia/$FOLDER/javadoc/index.html: \$(M2_PATH)/${ARTIFACT}/${VERSION}/${ARTIFACT}-${VERSION}-javadoc.jar versions.list
	@echo Extracting javadoc for ${VERSION}
	@rm -rf build/javadoc/morphia/$FOLDER/javadoc/
	@mkdir -p build/javadoc/morphia/$FOLDER/javadoc/
	@unzip -DD -q -o \$(M2_PATH)/${ARTIFACT}/${VERSION}/${ARTIFACT}-${VERSION}-javadoc.jar \\
		-d build/javadoc/morphia/$FOLDER/javadoc/
" >> Makefile-javadoc

DOCS="$DOCS build/javadoc/morphia/$FOLDER/javadoc/index.html"

  # Morphia's build ships the operator reference data in the javadoc jar; the operator-table shortcode renders it.
  # Only versions whose pages use the shortcode need it, and those must have it.
  if grep -qs "operator-table" content/morphia/$FOLDER/*.md
  then
    JAR="\$(M2_PATH)/${ARTIFACT}/${VERSION}/${ARTIFACT}-${VERSION}-javadoc.jar"
    # versions.list too: a new release of the same minor version is the same file name, with a jar that may be older
    echo "data/operators/$FOLDER.json: ${JAR} versions.list
	@echo Extracting operator data for ${VERSION}
	@mkdir -p data/operators
	@unzip -p ${JAR} resources/operators.json > \$@.tmp || \\
	  { rm -f \$@.tmp; echo \"${ARTIFACT}-${VERSION}-javadoc.jar has no resources/operators.json\"; exit 1; }
	@jq -e -f bin/operators.jq \\
	  \$@.tmp > /dev/null || { rm -f \$@.tmp; echo \"invalid operator data in ${ARTIFACT}-${VERSION}-javadoc.jar\"; exit 1; }
	@mv \$@.tmp \$@
" >> Makefile-javadoc
    OPERATORS="$OPERATORS data/operators/$FOLDER.json"
  fi
done < versions.list

cat << EOF >> Makefile-javadoc
alldocs: ${DOCS}

operatordata: ${OPERATORS}

.PHONY:
EOF
