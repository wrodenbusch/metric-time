# frozen_string_literal: true

require "test_helper"
require "uri"

# SPEC section 4: a stamp has the shape of an e-mail address and of user@host.
class GuardsTest < Minitest::Test
  E = EarthMetricTime
  STAMPS = ["2026@346.534", "2026@046.534", "2026@100.5"].freeze

  def test_stamp_like_recognises_stamps_and_not_addresses
    STAMPS.each { |s| assert E.stamp_like?(s), s }
    ["2026@346", "-0044@100.25", "10000@000.1", "2025@364", "2026@999.5"].each { |s| assert E.stamp_like?(s), s }
    ["user@example.com", "2026@example.com", "a@346.534", "2026@346.534.com", "2026@34.5", "2026@346.534\n",
     "@346.534", "534emt", "", nil, 2026].each { |s| refute E.stamp_like?(s), s.inspect }
  end

  # HAZARD, recorded rather than hidden: Ruby's own e-mail pattern ACCEPTS a stamp.
  # If a future Ruby stops accepting them this test fails, and the README warning can go.
  def test_uri_mailto_email_regexp_accepts_stamps_so_callers_must_guard
    STAMPS.each do |s|
      assert_match URI::MailTo::EMAIL_REGEXP, s, "Ruby's URI::MailTo::EMAIL_REGEXP no longer accepts #{s}: update README"
      guarded = !E.stamp_like?(s) && URI::MailTo::EMAIL_REGEXP.match?(s)
      refute guarded, s
    end
    assert !E.stamp_like?("user@example.com") && URI::MailTo::EMAIL_REGEXP.match?("user@example.com")
  end

  # http://2026@046.534/ is user "2026" at a host; the URL helper never produces that shape.
  def test_stamp_after_double_slash_is_userinfo_and_url_form_is_not
    bad = URI.parse("http://2026@046.534/")
    assert_equal "2026", bad.userinfo
    assert_equal "046.534", bad.host
    t = E.parse("2026@046.534")
    good = URI.parse("https://earthmetrictime.com/at/#{t.url(3)}?t=#{t.url(3)}")
    assert_nil good.userinfo
    assert_equal "earthmetrictime.com", good.host
    assert_equal "/at/2026%40046.534", good.path
    assert_equal t, E.parse_url(good.path.delete_prefix("/at/"))
    assert_equal t, E.parse_url(URI.decode_www_form(good.query).to_h.fetch("t"))
    refute_includes t.url, "@"
  end

  def test_restricted_form_is_the_only_at_free_fallback
    t = E.parse("2026@346.534")
    assert_equal "2026emt346.534", t.restricted(3)
    refute_match URI::MailTo::EMAIL_REGEXP, t.restricted(3)
    refute E.stamp_like?(t.restricted(3))
    assert_equal t, E.parse(t.restricted(3))
  end

  def test_stored_forms_never_begin_with_at_and_short_form_is_not_parsed
    t = E.parse("2026@346.534")
    [t.stamp, t.date, t.restricted, t.url, t.mjd, t.time].each { |s| refute s.start_with?("@"), s }
    assert_raises(E::ParseError) { E.parse(t.short) }
    assert_raises(E::ParseError) { E.parse(t.clock) }
  end
end
