package org.earthmetrictime

import java.io.File

internal actual fun readVectorsFile(): String =
    File(System.getProperty("emt.vectors") ?: error("emt.vectors not set")).readText()
