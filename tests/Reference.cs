// Translated from MajSimai and MajdataPlayAlpha, GPL-3.0
using MajSimai;
using MajSimai.Logging;
using System.Text;
using System.Text.RegularExpressions;
using System.Globalization;

CultureInfo.CurrentCulture = CultureInfo.InvariantCulture;
SimaiLogger.Current = new ConsoleSimaiLogger(SimaiLogLevel.None);
if (args.Length == 1)
{
    var peak = 0;
    string densest = "";
    var bodies = new Regex(@"(?ms)^&inote_(\d+)=(.*?)(?=^&|\z)");
    foreach (var file in Directory.EnumerateFiles(args[0], "maidata.txt", SearchOption.AllDirectories))
    foreach (Match body in bodies.Matches(File.ReadAllText(file)))
    {
        var chart = SimaiParser.ParseChart(body.Groups[2].Value);
        var seconds = new Queue<double>();
        foreach (var point in chart.NoteTimings)
        {
            while (seconds.Count > 0 && point.Timing-seconds.Peek() >= 1-1e-8) seconds.Dequeue();
            foreach (var note in point.Notes)
                if (!note.IsMine)
                    seconds.Enqueue(point.Timing);
            if (seconds.Count > peak)
            {
                peak = seconds.Count;
                densest = $"{file}\t{body.Groups[1].Value}";
            }
        }
    }
    Console.WriteLine($"{peak}\t{densest}");
    return;
}
var brackets = new Regex(@"\[[^\]]*\]", RegexOptions.Compiled);
var line = new StringBuilder();
while (Console.ReadLine() is string data)
{
    var chart = SimaiParser.ParseChart(Encoding.UTF8.GetString(Convert.FromBase64String(data)));
    int skipped = 0, touches = 0, holds = 0;
    line.Clear();
    foreach (var point in chart.NoteTimings)
    foreach (var n in point.Notes)
    {
        if (n.IsMine)
        {
            skipped++;
            continue;
        }
        var kind = n.Type.ToString().ToLowerInvariant();
        var pos = n.StartPosition.ToString();
        if (n.Type is SimaiNoteType.Touch or SimaiNoteType.TouchHold)
        {
            if (n.Type == SimaiNoteType.Touch) touches++;
            else holds++;
            pos = n.TouchArea == 'C' ? "C" : n.TouchArea + pos;
        }
        var shape = n.Type == SimaiNoteType.Slide ? brackets.Replace(n.RawContent, "") : "";
        var flags = (n.IsBreak ? 1 : 0) + (n.IsEx ? 2 : 0) + (n.IsStar ? 4 : 0) + (n.IsEach ? 8 : 0) + (n.IsHanabi ? 16 : 0);
        line.Append($"{kind},{pos},{flags},{point.Timing:R},{n.HoldTime+n.SlideTime:R},{n.SlideStartTime:R},{shape};");
    }
    Console.WriteLine($"{skipped} {touches} {holds} {line}");
}
