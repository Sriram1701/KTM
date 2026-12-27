allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

val localProps = java.util.Properties()
val localPropsFile = rootProject.file("local.properties")
if (localPropsFile.exists()) {
    localProps.load(localPropsFile.inputStream())
}
val overrideNdkVersion = localProps.getProperty("NDK_VERSION")?.takeIf { it.isNotBlank() }

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
    if (overrideNdkVersion != null) {
        afterEvaluate {
            extensions.findByName("android")?.let { androidExt ->
                try {
                    val method = androidExt.javaClass.getMethod("setNdkVersion", String::class.java)
                    method.invoke(androidExt, overrideNdkVersion)
                } catch (_: Exception) {}
            }
        }
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
