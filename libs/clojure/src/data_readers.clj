;; #emt "2026@346.534" reads as a com.earthmetrictime.EmtInstant, once earthmetrictime.core is loaded.
;; The qualified tag #emt/instant is the same thing, for code bases that keep to the convention
;; that unqualified tags belong to Clojure itself.
{emt         earthmetrictime.core/read-emt
 emt/instant earthmetrictime.core/read-emt}
