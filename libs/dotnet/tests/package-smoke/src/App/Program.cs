// Smoke.Report() lives in NsLib: compiled against lib/netstandard2.0, executed here against
// whatever the net8.0 application resolved (lib/net8.0).
System.Console.WriteLine(Smoke.Report());
