package com.earthmetrictime

internal actual fun readVectorsFile(): String {
    val path = js("process.env.EMT_VECTORS") as String? ?: error("EMT_VECTORS not set")
    return js("require('fs')").readFileSync(path, "utf8") as String
}
