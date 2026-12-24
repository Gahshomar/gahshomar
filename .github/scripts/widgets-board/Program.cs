// WidgetsBoard install <Store product id>…   the board's own parts, from the Microsoft Store
// WidgetsBoard run <folder>                  pins and uses the widgets; pictures go to the folder
// WidgetsBoard palette <folder>              uses Gahshomar in the PowerToys Command Palette
switch (args)
{
    case ["install", .. var products]:
        var done = true;
        foreach (var p in products) done &= await Store.Install(p);
        return done ? 0 : 1;
    case ["run", var folder]:
        Directory.CreateDirectory(folder);
        using (var board = new Board(folder)) return board.Run() ? 0 : 1;
    case ["palette", var folder]:
        Directory.CreateDirectory(folder);
        using (var palette = new CommandPalette(folder)) return palette.Run() ? 0 : 1;
    default:
        return 2;
}
