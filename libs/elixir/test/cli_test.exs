defmodule EarthMetricTime.CLITest do
  use ExUnit.Case, async: true

  # `emt batch` runs in a separate BEAM so that its standard input is a real byte stream.
  defp batch(input), do: run(~s(["batch"]), input)

  defp run(args, input) do
    dir = Path.join(System.tmp_dir!(), "emt-cli-test-#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)
    in_file = Path.join(dir, "in")
    File.write!(in_file, input)

    pa =
      Path.join(Mix.Project.build_path(), "lib/*/ebin")
      |> Path.wildcard()
      |> Enum.map_join(" ", &"-pa '#{&1}'")

    cmd = "elixir #{pa} -e 'EarthMetricTime.CLI.main(#{args})' < '#{in_file}' 2>&1"
    {out, status} = System.cmd("sh", ["-c", cmd])
    File.rm_rf!(dir)
    {out, status}
  end

  test "batch answers ERR for a line with characters above U+00FF and keeps going" do
    # Regression: full-width digits crashed the process with IO.StreamError {:no_translation, :unicode, :latin1}.
    {out, status} = batch("parse\t２０２６@346\nparse\t2026@346.534\n")
    assert status == 0
    assert out == "ERR\n1796906937600000000\n"
  end

  test "a non-integer -p is a one-line error, not a stack trace" do
    # Regression: String.to_integer ran outside the try and the user saw an ArgumentError trace.
    {out, status} = run(~s(["-p", "x", "now"]), "")
    assert status == 1
    assert out == ~s(emt: not an integer: "x"\n)
  end
end
