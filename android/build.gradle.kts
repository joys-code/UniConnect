import com.android.build.api.variant.LibraryAndroidComponentsExtension
import java.io.File
import java.util.Properties

fun resolveLocalSdkDir(root: File): File? {
    val env = System.getenv("ANDROID_HOME") ?: System.getenv("ANDROID_SDK_ROOT")
    val props = Properties()
    val localProps = File(root, "local.properties")
    if (localProps.exists()) {
        localProps.inputStream().use { props.load(it) }
    }
    val raw = props.getProperty("sdk.dir") ?: env ?: return null
    return File(raw).takeIf { it.exists() }
}

fun resolveInstalledNdkVersion(root: File, preferred: String?): String? {
    val sdkDir = resolveLocalSdkDir(root) ?: return preferred
    val ndkRoot = File(sdkDir, "ndk")
    if (preferred != null && File(File(ndkRoot, preferred), "source.properties").isFile) {
        return preferred
    }
    return ndkRoot.listFiles()
        ?.filter { it.isDirectory && File(it, "source.properties").isFile }
        ?.map { it.name }
        ?.sorted()
        ?.lastOrNull()
        ?: preferred
}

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
}
subprojects {
    project.evaluationDependsOn(":app")
}
subprojects {
    pluginManager.withPlugin("com.android.library") {
        extensions.configure<LibraryAndroidComponentsExtension> {
            finalizeDsl { ext ->
                resolveInstalledNdkVersion(rootProject.projectDir, ext.ndkVersion)?.let { resolved ->
                    if (resolved != ext.ndkVersion) {
                        ext.ndkVersion = resolved
                    }
                }
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
