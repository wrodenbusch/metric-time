package org.earthmetrictime;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.net.URI;
import javax.validation.Validation;
import javax.validation.Validator;
import javax.validation.ValidatorFactory;
import javax.validation.constraints.Email;
import org.apache.commons.validator.routines.EmailValidator;
import org.apache.commons.validator.routines.UrlValidator;
import org.hibernate.validator.messageinterpolation.ParameterMessageInterpolator;
import org.junit.jupiter.api.Test;

/**
 * SPEC section 4: a stamp has the shape of an e-mail address. These tests pin down what the
 * validators a Java project is likely to have actually do with one. Where a validator ACCEPTS a
 * stamp, the test asserts that fact so the README's warning stays true; it is a documented
 * hazard, not a pass.
 */
class InteropGuardTest {

    private static final String[] STAMPS = {"2026@346.534", "2026@046.534", "2026@100.5"};

    static final class Bean {
        @Email
        final String value;

        Bean(String value) {
            this.value = value;
        }
    }

    @Test
    void commonsValidatorDoesNotTakeAStampForAnEmailOrUrl() {
        EmailValidator email = EmailValidator.getInstance();
        EmailValidator emailLocal = EmailValidator.getInstance(true);
        UrlValidator url = new UrlValidator();
        for (String s : STAMPS) {
            assertFalse(email.isValid(s), s);
            assertFalse(emailLocal.isValid(s), s);
            assertFalse(url.isValid(s), s);
        }
    }

    /**
     * HAZARD, asserted so that it cannot change unnoticed: Bean Validation's {@code @Email} as
     * implemented by Hibernate Validator accepts a stamp.
     */
    @Test
    void hibernateValidatorEmailConstraintBehaviourIsKnown() {
        try (ValidatorFactory factory = Validation.byDefaultProvider().configure()
                .messageInterpolator(new ParameterMessageInterpolator()).buildValidatorFactory()) {
            Validator validator = factory.getValidator();
            for (String s : STAMPS) {
                boolean acceptedAsEmail = validator.validate(new Bean(s)).isEmpty();
                assertTrue(acceptedAsEmail, "Hibernate Validator @Email now rejects " + s
                        + ": update README and STATUS, which say it accepts stamps");
            }
            // The restricted and URL forms are not e-mail shaped.
            EmtInstant t = EmtInstant.parse("2026@346.534");
            assertFalse(validator.validate(new Bean(t.formatRestricted(3))).isEmpty());
            assertFalse(validator.validate(new Bean(t.formatUrl(3))).isEmpty());
        }
    }

    /** SPEC 4.2: directly after "//" a stamp is user-info and a host. The URL form is not. */
    @Test
    void stampAfterDoubleSlashIsUserInfo() throws Exception {
        URI hazard = URI.create("http://2026@046.534/");
        assertEquals("2026@046.534", hazard.getRawAuthority()); // the stamp became the authority
        assertEquals("/", hazard.getPath());
        java.net.URL hazardUrl = hazard.toURL();
        assertEquals("2026", hazardUrl.getUserInfo());
        assertEquals("046.534", hazardUrl.getHost());
        EmtInstant t = EmtInstant.parse("2026@046.534");
        URI safe = URI.create("https://earthmetrictime.org/t/" + t.formatUrl(3));
        assertEquals(null, safe.getUserInfo());
        assertEquals("earthmetrictime.org", safe.getHost());
        assertEquals("/t/2026@046.534", safe.getPath());
        assertEquals(t, EmtInstant.parseUrl(safe.getRawPath().substring(3)));
        // A bare stamp is not an absolute URI and has no host.
        URI bare = URI.create("2026@346.534");
        assertFalse(bare.isAbsolute());
        assertEquals(null, bare.getHost());
    }
}
