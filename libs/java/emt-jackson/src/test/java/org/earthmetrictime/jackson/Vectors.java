package org.earthmetrictime.jackson;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.io.File;
import java.io.IOException;
import java.io.UncheckedIOException;

/** Loads the shared vectors/vectors.json from the repository root. Never a copy. */
final class Vectors {

    private static JsonNode root;

    private Vectors() {
    }

    static synchronized JsonNode root() {
        if (root == null) {
            try {
                root = new ObjectMapper().readTree(locate());
            } catch (IOException e) {
                throw new UncheckedIOException(e);
            }
        }
        return root;
    }

    static File locate() {
        String explicit = System.getProperty("emt.vectors");
        if (explicit != null && !explicit.isEmpty() && !explicit.startsWith("${")) {
            return new File(explicit);
        }
        File dir = new File(System.getProperty("user.dir")).getAbsoluteFile();
        while (dir != null) {
            File f = new File(dir, "vectors/vectors.json");
            if (f.isFile() && new File(dir, "SPEC.md").isFile()) {
                return f;
            }
            dir = dir.getParentFile();
        }
        throw new IllegalStateException("vectors/vectors.json not found above " + System.getProperty("user.dir")
                + "; pass -Demt.vectors=/path/to/vectors.json");
    }
}
