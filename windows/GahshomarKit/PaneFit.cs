namespace Gahshomar.Kit;

/// <summary>The widths of the calendar page's side columns: what the user chose, made smaller when
/// the window has no room for it (the middle column has a least width too).</summary>
public static class PaneFit
{
    public const double Divider = 16;
    /// <summary>Two panes: least widths of the calendar with the pinned dates, and of the day.</summary>
    public const double Left2 = 476, Day2 = 300, Day2Most = 560;
    /// <summary>Three panes: least widths of the calendar, the pinned dates and the day.</summary>
    public const double Cal3 = 320, Pins3 = 680, Day3 = 340;

    /// <summary>The most the day column may take beside the calendar, in this width.</summary>
    public static double MostDay(double width) => Math.Clamp(width - Divider - Left2, Day2, Day2Most);

    public static double Two(double width, double day) => Math.Clamp(day, Day2, MostDay(width));

    /// <summary>The room for the two side columns together, in this width.</summary>
    public static double Sides(double width) => Math.Max(width - 2 * Divider - Pins3, Cal3 + Day3);

    /// <summary>Both give up room in proportion to what they have above their least width.</summary>
    public static (double Cal, double Day) Three(double width, double cal, double day)
    {
        cal = Math.Max(cal, Cal3);
        day = Math.Max(day, Day3);
        var over = cal + day - Sides(width);
        if (over <= 0) return (cal, day);
        var spare = cal - Cal3 + day - Day3;
        return (cal - over * (cal - Cal3) / spare, day - over * (day - Day3) / spare);
    }
}
