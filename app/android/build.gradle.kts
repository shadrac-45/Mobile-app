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

    // Pin dynamic '+' AndroidX test dependencies used by Flutter's :integration_test
    // plugin so release builds stay deterministic and succeed without remote Maven metadata queries.
    configurations.configureEach {
        resolutionStrategy.eachDependency {
            if (requested.group == "androidx.test" &&
                requested.name == "runner" &&
                (requested.version?.contains("+") == true)
            ) {
                useVersion("1.2.0")
            } else if (requested.group == "androidx.test" &&
                requested.name == "rules" &&
                (requested.version?.contains("+") == true)
            ) {
                useVersion("1.2.0")
            } else if (requested.group == "androidx.test.espresso" &&
                requested.name == "espresso-core" &&
                (requested.version?.contains("+") == true)
            ) {
                useVersion("3.3.0")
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
