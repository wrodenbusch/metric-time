;; #emt/instant "2026@346.534" reads as a com.earthmetrictime.EmtInstant, once earthmetrictime.core
;; is loaded. Only the namespace-qualified tag is registered: unqualified tags are reserved for
;; Clojure itself. For a REPL-only short form see the README ("The #emt/instant tag").
{emt/instant earthmetrictime.core/read-emt}
