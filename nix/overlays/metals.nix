final: prev:
let
  metalsVersion = "2.0.0-RC1";
in
(prev.metals.override { jre = final.jdk21; }).overrideAttrs (finalAttrs: prevAttrs: {
  version = metalsVersion;
  deps = prev.stdenv.mkDerivation {
    name = "${prevAttrs.pname}-deps-${metalsVersion}";
    buildCommand = ''
      export COURSIER_CACHE=$(pwd)
      ${prev.coursier}/bin/cs fetch org.scalameta:metals_2.13:${metalsVersion} \
        -r bintray:scalacenter/releases \
        -r sonatype:snapshots > deps
      mkdir -p $out/share/java
      cp $(< deps) $out/share/java/
    '';
    outputHashMode = "recursive";
    outputHashAlgo = "sha256";
    outputHash = "sha256-9GtXHUyZLovtqwTyxryQu3ifwfYpxMH7yvE/Qro3F4c=";
  };
  buildInputs = [ finalAttrs.deps ];

  # Metals 2 uses javac internals for indexing; without these exports JDK 21 will throw an IllegalAccessError.
  # The list is META-INF/metals-required-vm-options.txt in the metals jar.
  extraJavaOpts =
    prevAttrs.extraJavaOpts
    + " "
    + builtins.concatStringsSep " " [
      "--add-exports=jdk.compiler/com.sun.tools.javac.api=ALL-UNNAMED"
      "--add-exports=jdk.compiler/com.sun.tools.javac.code=ALL-UNNAMED"
      "--add-exports=jdk.compiler/com.sun.tools.javac.comp=ALL-UNNAMED"
      "--add-exports=jdk.compiler/com.sun.tools.javac.file=ALL-UNNAMED"
      "--add-exports=jdk.compiler/com.sun.tools.javac.jvm=ALL-UNNAMED"
      "--add-exports=jdk.compiler/com.sun.tools.javac.main=ALL-UNNAMED"
      "--add-exports=jdk.compiler/com.sun.tools.javac.model=ALL-UNNAMED"
      "--add-exports=jdk.compiler/com.sun.tools.javac.parser=ALL-UNNAMED"
      "--add-exports=jdk.compiler/com.sun.tools.javac.processing=ALL-UNNAMED"
      "--add-exports=jdk.compiler/com.sun.tools.javac.resources=ALL-UNNAMED"
      "--add-exports=jdk.compiler/com.sun.tools.javac.tree=ALL-UNNAMED"
      "--add-exports=jdk.compiler/com.sun.tools.javac.util=ALL-UNNAMED"
      "--add-opens=java.base/java.nio=ALL-UNNAMED"
      "--add-opens=java.base/sun.nio.ch=ALL-UNNAMED"
      "--add-opens=jdk.compiler/com.sun.tools.javac.code=ALL-UNNAMED"
      "--add-opens=jdk.compiler/com.sun.tools.javac.comp=ALL-UNNAMED"
      "--add-opens=jdk.compiler/com.sun.tools.javac.file=ALL-UNNAMED"
      "--add-opens=jdk.compiler/com.sun.tools.javac.parser=ALL-UNNAMED"
    ];
})
