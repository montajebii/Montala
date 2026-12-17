allprojects {
    repositories {
        // Mirrors first — see settings.gradle.kts for the rationale.
        maven { url = uri("https://maven.aliyun.com/repository/google") }
        maven { url = uri("https://maven.aliyun.com/repository/public") }
        // Flutter's Android engine artifacts (libflutter.so / libapp.so per ABI)
        // are published to storage.googleapis.com, which is blocked here.
        // FLUTTER_ENGINE_MAVEN points CI (where the mirror is unreliable but
        // the official host is reachable) at the official repository; local
        // builds keep using the mirror.
        maven {
            url = uri(
                System.getenv("FLUTTER_ENGINE_MAVEN")
                    ?: "https://storage.flutter-io.cn/download.flutter.io"
            )
        }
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
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
