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

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
    if (name == "flutter_image_compress_common") {
        // The plugin also ships a conditional legacy fallback for older AGP.
        // Check the applied plugin rather than searching its Gradle source.
        pluginManager.withPlugin("org.jetbrains.kotlin.android") {
            error("Photo compression must use AGP built-in Kotlin. Check the plugin version.")
        }
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
