package org.gahshomar.app.ui

import androidx.compose.ui.unit.Dp
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.FilledTonalButton
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.FlowRow
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.gestures.rememberDraggableState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.CalendarMonth
import androidx.compose.material.icons.filled.Menu
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.PushPin
import androidx.compose.material.icons.outlined.CalendarMonth
import androidx.compose.material.icons.outlined.EventAvailable
import androidx.compose.material.icons.outlined.PushPin
import androidx.compose.material3.Badge
import androidx.compose.material3.BadgedBox
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExtendedFloatingActionButton
import androidx.compose.material3.FloatingActionButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationRail
import androidx.compose.material3.NavigationRailItem
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.material3.FilledTonalIconToggleButton
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.foundation.focusable
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.PointerIcon
import androidx.compose.ui.input.pointer.pointerHoverIcon
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.filterNotNull
import org.gahshomar.shared.TourStep
import org.gahshomar.shared.other

/** The app: phones get Calendar and Pinned tabs; big screens the board (month and pinned
 *  dates on one side, the selected day and what is coming on the other). */
/** Smallest month column and side column of the board, and so the smallest window for it. */
val MAIN_MIN = 360.dp
val SIDE_MIN = 240.dp
val BOARD_MIN = 720.dp
/** Three panes from this window width: month, pinned dates and the selected day each get room. */
val THREE_MIN = 1440.dp
val MONTH3_MIN = 360.dp
val PINS_MIN = 480.dp
val SIDE3_MIN = 320.dp

@Composable
fun GahshomarApp(s: AppState) {
    val snack = remember { SnackbarHostState() }
    // One-shot: the message is taken before it shows, so a rotation, language or theme change
    // (which recreates the screen) does not show it again.
    LaunchedEffect(Unit) {
        // A newer message takes the place of the one that shows, instead of waiting for it.
        androidx.compose.runtime.snapshotFlow { s.message }.filterNotNull().collectLatest { m ->
            s.message = null
            snack.showSnackbar(m)
        }
    }
    // Settings hides the snackbar host, which pauses a showing message's timer: drop it there,
    // or it comes back every time Settings closes.
    LaunchedEffect(s.settings) { if (s.settings) snack.currentSnackbarData?.dismiss() }
    BoxWithConstraints(Modifier.fillMaxSize()) {
        // The board needs room for a month column of MAIN_MIN and a side column of SIDE_MIN:
        // portrait tablets and foldables below that get the phone layout, never a squashed board.
        val board = maxWidth >= BOARD_MIN && maxHeight >= 480.dp
        when {
            s.settings -> SettingsScreen(s)
            board -> Board(s, snack)
            else -> Phone(s, snack, short = maxHeight < 480.dp, dayHeight = if (maxHeight < 700.dp) 40.dp else 46.dp)
        }
        s.editing?.let { EventEditor(s, it, fullScreen = !board) }
        if (s.exporting) ExportScreen(s, fullScreen = !board)
        TourOverlay(s)
    }
    BackHandler(s.tour != null) { s.tour = null; s.store.tourSeen = true }
}

@Composable
private fun MoreMenu(s: AppState, tourStep: TourStep? = TourStep.Export) {
    var open by remember { mutableStateOf(false) }
    Box(if (tourStep != null) Modifier.tourTarget(s, tourStep) else Modifier) {
        IconButton(onClick = { open = true }) { Icon(Icons.Filled.MoreVert, s.fmt.t.more) }
        DropdownMenu(open, { open = false }) {
            DropdownMenuItem(text = { Text(s.fmt.t.addToCalendar) }, onClick = { open = false; s.exporting = true })
            DropdownMenuItem(text = { Text(s.fmt.t.settings) }, onClick = { open = false; s.settings = true })
        }
    }
}

@Composable
private fun MenuButton(s: AppState) {
    IconButton(onClick = { s.settings = true }, modifier = Modifier.tourTarget(s, TourStep.Settings)) {
        Icon(Icons.Filled.Menu, s.fmt.t.settings)
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun Phone(s: AppState, snack: SnackbarHostState, short: Boolean = false, dayHeight: Dp) {
    val f = s.fmt
    val list = s.list()
    val listState = rememberLazyListState()
    if (!short) TourScroll(s, listState, dayUnderMonth = false)
    BackHandler(s.tab == Tab.Pinned) { s.tab = Tab.Calendar }
    Scaffold(
        topBar = {
            if (s.tab == Tab.Calendar) {
                Row(
                    Modifier.fillMaxWidth().background(MaterialTheme.colorScheme.surface).statusBarsPadding()
                        .height(64.dp).padding(horizontal = 4.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    MenuButton(s)
                    CalendarSwitch(s, Modifier.weight(1f).padding(horizontal = 4.dp))
                    TodayIconButton(s)
                    MoreMenu(s)
                }
            } else {
                TopAppBar(
                    title = { Text(f.t.pins) },
                    actions = { if (s.pins.isNotEmpty()) TextButton(onClick = { s.setPinOrder(emptyList()) }) { Text(f.t.clearAll) } },
                )
            }
        },
        bottomBar = {
            // Landscape phones get a side rail instead (below), so the month grid has the height.
            if (!short) NavigationBar {
                NavigationBarItem(
                    selected = s.tab == Tab.Calendar, onClick = { s.tab = Tab.Calendar },
                    icon = { Icon(if (s.tab == Tab.Calendar) Icons.Filled.CalendarMonth else Icons.Outlined.CalendarMonth, null) },
                    label = { Text(f.t.calendarTab) },
                )
                NavigationBarItem(
                    selected = s.tab == Tab.Pinned, onClick = { s.tab = Tab.Pinned },
                    modifier = Modifier.tourTarget(s, TourStep.Pins),
                    icon = {
                        BadgedBox(badge = { if (s.pins.isNotEmpty()) Badge { Text(f.num(s.pins.size)) } }) {
                            Icon(if (s.tab == Tab.Pinned) Icons.Filled.PushPin else Icons.Outlined.PushPin, null)
                        }
                    },
                    label = { Text(f.t.pinnedTab) },
                )
            }
        },
        floatingActionButton = {
            if (s.tab == Tab.Calendar && !short) {
                ExtendedFloatingActionButton(
                    onClick = { s.newEvent() }, icon = { Icon(Icons.Filled.Add, f.t.newEvent) }, text = { Text(f.t.newEvent) },
                    modifier = Modifier.tourTarget(s, TourStep.New),
                )
            }
        },
        snackbarHost = { SnackbarHost(snack) },
    ) { pad ->
        if (short) {
            // Landscape phones and low desktop windows: a rail with New, then the grid beside the
            // day and its list, so the whole month shows at rest and no floating button covers it.
            // A window too narrow for two columns has the day and its list under the grid.
            val month = @Composable {
                if (s.tab == Tab.Pinned) {
                    Row(Modifier.fillMaxWidth().padding(horizontal = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                        CalendarSwitch(s, Modifier.weight(1f).padding(horizontal = 4.dp))
                        TodayIconButton(s)
                    }
                }
                QuickNav(s, Modifier.padding(start = 12.dp, end = 4.dp))
                MonthGridView(s, cellHeight = if (s.tab == Tab.Pinned) 34.dp else 38.dp, modifier = Modifier.padding(horizontal = 8.dp), tapPins = s.tab == Tab.Pinned)
            }
            Row(Modifier.fillMaxSize().padding(pad)) {
                PhoneRail(s)
                BoxWithConstraints(Modifier.weight(1f).fillMaxHeight()) {
                    val beside = maxWidth >= 520.dp
                    TourScroll(s, listState, dayUnderMonth = !beside)
                    Row(Modifier.fillMaxSize()) {
                        if (beside) Column(Modifier.weight(1.1f).verticalScroll(rememberScrollState())) { month() }
                        if (s.tab == Tab.Calendar) {
                            LazyColumn(Modifier.weight(1f).testTag("calendar"), state = listState) {
                                if (!beside) item { Column { month() } }
                                item { DayLine(s, Modifier.padding(start = 16.dp, end = 8.dp)) }
                                item(key = "head") {
                                    Column(Modifier.tourTarget(s, TourStep.Events)) {
                                        if (list.isEmpty()) NothingComingUp(s)
                                        list.take(3).forEach { ItemRow(s, it) }
                                    }
                                }
                                items(list.drop(3), key = { it.kind.name + it.id + it.date }) { ItemRow(s, it) }
                                item { SampleNote(s, Modifier.padding(16.dp)) }
                            }
                        } else {
                            Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).testTag("pinned")) {
                                if (!beside) month()
                                DayLine(s, Modifier.padding(start = 16.dp, end = 8.dp))
                                PinnedList(s, table = false, modifier = Modifier.padding(end = 8.dp))
                            }
                        }
                    }
                }
            }
        } else if (s.tab == Tab.Calendar) {
            // The list ends above the button's band, so the button never covers a row, the example note or its link.
            LazyColumn(Modifier.fillMaxSize().padding(pad).padding(bottom = 80.dp).fadeEnd(listState).testTag("calendar"), state = listState, contentPadding = PaddingValues(bottom = 8.dp)) {
                item { QuickNav(s, Modifier.padding(start = 12.dp, end = 4.dp)) }
                // A small phone gets lower rows, so what is coming up still shows without scrolling.
                item { MonthGridView(s, cellHeight = dayHeight, modifier = Modifier.padding(horizontal = 8.dp)) }
                item { DayLine(s, Modifier.padding(start = 16.dp, end = 8.dp)) }
                // The first rows are what the tour's "What's coming" step rings.
                item(key = "head") {
                    Column(Modifier.tourTarget(s, TourStep.Events)) {
                        if (list.isEmpty()) NothingComingUp(s)
                        list.take(3).forEach { ItemRow(s, it) }
                    }
                }
                items(list.drop(3), key = { it.kind.name + it.id + it.date }) { ItemRow(s, it) }
                item { SampleNote(s, Modifier.padding(16.dp)) }
            }
        } else {
            // The month grid with its quick controls stays on top: a tap on a day pins or unpins it.
            Column(Modifier.fillMaxSize().padding(pad).verticalScroll(rememberScrollState()).testTag("pinned")) {
                Row(Modifier.fillMaxWidth().padding(horizontal = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                    CalendarSwitch(s, Modifier.weight(1f).padding(horizontal = 4.dp))
                    TodayIconButton(s)
                }
                QuickNav(s, Modifier.padding(start = 12.dp, end = 4.dp))
                MonthGridView(s, cellHeight = 40.dp, modifier = Modifier.padding(horizontal = 8.dp), tapPins = true)
                DayLine(s, Modifier.padding(start = 16.dp, end = 8.dp))
                PinnedList(s, table = false, modifier = Modifier.padding(end = 8.dp))
            }
        }
    }
}

/** While there is more below, the list fades out at its end instead of cutting a line of text. */
private fun Modifier.fadeEnd(list: LazyListState) = graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }.drawWithContent {
    drawContent()
    val h = 24.dp.toPx()
    if (list.canScrollForward) drawRect(
        Brush.verticalGradient(listOf(Color.Black, Color.Transparent), startY = size.height - h, endY = size.height),
        topLeft = Offset(0f, size.height - h), blendMode = BlendMode.DstIn,
    )
}

/** The tour steps about the selected day's line and the list under it. */
private val DAY_STEPS = setOf(TourStep.Day, TourStep.Other, TourStep.Events, TourStep.Pin)

/** Puts what a tour step names on screen: the month at the top of the list, or the day under it. */
@Composable
private fun TourScroll(s: AppState, list: LazyListState, dayUnderMonth: Boolean) {
    LaunchedEffect(s.tour, dayUnderMonth) {
        val step = s.tour ?: return@LaunchedEffect
        if (dayUnderMonth && step in DAY_STEPS) list.scrollToItem(1)
        else if (step != TourStep.Events) list.scrollToItem(0)
    }
}

/** Landscape phones: the two tabs and New on a rail. */
@Composable
private fun PhoneRail(s: AppState) {
    val f = s.fmt
    NavigationRail(
        header = {
            FloatingActionButton(onClick = { s.newEvent() }, modifier = Modifier.tourTarget(s, TourStep.New)) {
                Icon(Icons.Filled.Add, f.t.newEvent)
            }
        },
    ) {
        NavigationRailItem(
            selected = s.tab == Tab.Calendar, onClick = { s.tab = Tab.Calendar },
            icon = { Icon(if (s.tab == Tab.Calendar) Icons.Filled.CalendarMonth else Icons.Outlined.CalendarMonth, null) },
            label = { Text(f.t.calendarTab) },
        )
        NavigationRailItem(
            selected = s.tab == Tab.Pinned, onClick = { s.tab = Tab.Pinned },
            modifier = Modifier.tourTarget(s, TourStep.Pins),
            icon = {
                BadgedBox(badge = { if (s.pins.isNotEmpty()) Badge { Text(f.num(s.pins.size)) } }) {
                    Icon(if (s.tab == Tab.Pinned) Icons.Filled.PushPin else Icons.Outlined.PushPin, null)
                }
            },
            label = { Text(f.t.pinnedTab) },
        )
    }
}

/** Big screens: rail; month and pinned dates; a resizable side column with the selected day. */
@Composable
private fun Board(s: AppState, snack: SnackbarHostState) {
    val f = s.fmt
    Scaffold(snackbarHost = { SnackbarHost(snack) }) { pad ->
        Row(Modifier.fillMaxSize().padding(pad)) {
            NavigationRail(
                header = {
                    MenuButton(s)
                    FloatingActionButton(onClick = { s.newEvent() }, modifier = Modifier.tourTarget(s, TourStep.New)) {
                        Icon(Icons.Filled.Add, f.t.editorNew)
                    }
                },
            ) {
                Spacer(Modifier.height(12.dp))
                NavigationRailItem(selected = true, onClick = { s.tab = Tab.Calendar }, icon = { Icon(Icons.Filled.CalendarMonth, null) }, label = { Text(f.t.calendarTab) })
            }
            BoxWithConstraints(Modifier.fillMaxSize()) {
                val total = maxWidth
                if (total >= THREE_MIN - RAIL) ThreePanes(s, total) else TwoPanes(s, total)
            }
        }
    }
}

/** The navigation rail's width, which the panes' window widths leave out. */
private val RAIL = 80.dp

/** Medium and large windows: month and pinned dates | the selected day. */
@Composable
private fun TwoPanes(s: AppState, total: Dp) {
    val density = LocalDensity.current
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    var side by remember { mutableFloatStateOf(s.store.sideWidth.takeIf { it > 0f } ?: 360f) }
    val sideMax = (total - MAIN_MIN - 16.dp).value.coerceAtLeast(SIDE_MIN.value)
    val sideDp = side.coerceIn(SIDE_MIN.value, sideMax)
    Row(Modifier.fillMaxSize()) {
        Column(Modifier.weight(1f).fillMaxHeight().verticalScroll(rememberScrollState()).padding(start = 8.dp, end = 8.dp, top = 8.dp)) {
            // Without room for month, year, arrows and Today on one line, Today goes up beside the switch.
            BoxWithConstraints {
                val narrow = maxWidth < 440.dp * LocalDensity.current.fontScale
                Column { MonthControls(s, narrow) }
            }
            // A bit smaller than on phones, so more pinned dates fit under it.
            MonthGridView(s, cellHeight = 44.dp)
            Spacer(Modifier.height(12.dp))
            PinsCard(s, Modifier.fillMaxWidth()) { BoxWithConstraints { PinnedList(s, table = maxWidth >= 520.dp) } }
            Spacer(Modifier.height(16.dp))
        }
        PaneHandle("divider") { d ->
            side = (side.coerceIn(SIDE_MIN.value, sideMax) + with(density) { d.toDp().value } * if (rtl) 1 else -1).coerceIn(SIDE_MIN.value, sideMax)
            if (d == 0f) s.store.sideWidth = side
        }
        SideColumn(s, Modifier.width(sideDp.dp).fillMaxHeight().padding(end = 12.dp, top = 8.dp, bottom = 12.dp))
    }
}

/** Very wide windows: month | pinned dates, full height | the selected day. Both handles resize. */
@Composable
private fun ThreePanes(s: AppState, total: Dp) {
    val density = LocalDensity.current
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    var month by remember { mutableFloatStateOf(s.store.monthWidth.takeIf { it > 0f } ?: 416f) }
    var side by remember { mutableFloatStateOf(s.store.sideWidth.takeIf { it > 0f } ?: 376f) }
    // The pinned table keeps at least PINS_MIN; the two handles share what is left.
    val room = (total - PINS_MIN - 32.dp - 12.dp).value
    val monthDp = month.coerceIn(MONTH3_MIN.value, (room - SIDE3_MIN.value).coerceAtLeast(MONTH3_MIN.value))
    val sideDp = side.coerceIn(SIDE3_MIN.value, (room - monthDp).coerceAtLeast(SIDE3_MIN.value))
    val sign = if (rtl) -1 else 1
    Row(Modifier.fillMaxSize().testTag("three-panes")) {
        Column(Modifier.width(monthDp.dp).fillMaxHeight().verticalScroll(rememberScrollState()).padding(start = 8.dp, top = 8.dp)) {
            MonthControls(s, narrow = true)
            MonthGridView(s, cellHeight = 44.dp)
        }
        PaneHandle("divider-month") { d ->
            val max = room - SIDE3_MIN.value
            month = (month.coerceIn(MONTH3_MIN.value, max) + with(density) { d.toDp().value } * sign).coerceIn(MONTH3_MIN.value, max)
            if (d == 0f) s.store.monthWidth = month
        }
        PinsCard(s, Modifier.weight(1f).fillMaxHeight().padding(vertical = 12.dp), big = true) {
            PinnedList(s, table = true, split = true, modifier = Modifier.verticalScroll(rememberScrollState()))
        }
        PaneHandle("divider") { d ->
            side = (side.coerceIn(SIDE3_MIN.value, room - monthDp) - with(density) { d.toDp().value } * sign).coerceIn(SIDE3_MIN.value, room - monthDp)
            if (d == 0f) s.store.sideWidth = side
        }
        SideColumn(s, Modifier.width(sideDp.dp).fillMaxHeight().padding(end = 12.dp, top = 12.dp, bottom = 12.dp), threePanes = true)
    }
}

/** The calendar switch, then month, year, arrows and Today. A narrow pane (three panes) puts
 *  Today beside the switch, so month, year and the arrows stay on one row. */
@Composable
private fun MonthControls(s: AppState, narrow: Boolean = false) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        CalendarSwitch(s, if (narrow) Modifier.weight(1f) else Modifier.widthIn(max = 320.dp).fillMaxWidth())
        if (narrow) { Spacer(Modifier.width(8.dp)); TodayButton(s); Spacer(Modifier.width(4.dp)) }
    }
    if (narrow) QuickNav(s) else QuickNav(s) { Spacer(Modifier.width(8.dp)); TodayButton(s) }
}

/** The pinned dates' card: title, count and Clear all over the list. */
@Composable
private fun PinsCard(s: AppState, modifier: Modifier, big: Boolean = false, content: @Composable () -> Unit) {
    val f = s.fmt
    Surface(color = MaterialTheme.colorScheme.surfaceContainerLow, shape = RoundedCornerShape(if (big) 24.dp else 16.dp), modifier = modifier.tourTarget(s, TourStep.Pins)) {
        Column(Modifier.padding(8.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Outlined.PushPin, null, Modifier.padding(start = 8.dp).size(if (big) 20.dp else 18.dp), tint = MaterialTheme.colorScheme.primary)
                Text(f.t.pins, Modifier.padding(horizontal = 8.dp), style = if (big) MaterialTheme.typography.titleMedium else MaterialTheme.typography.titleSmall)
                if (s.pins.isNotEmpty()) Badge(containerColor = MaterialTheme.colorScheme.secondaryContainer) { Text(f.num(s.pins.size)) }
                Spacer(Modifier.weight(1f))
                if (s.pins.isNotEmpty()) TextButton(onClick = { s.setPinOrder(emptyList()) }) { Text(f.t.clearAll) }
            }
            content()
        }
    }
}

/** A pane divider: drag it, or focus it and press the left and right arrow keys, to resize.
 *  [onDrag] gets the movement in pixels, then 0 when it ends, to save the width. */
@Composable
private fun PaneHandle(tag: String, onDrag: (Float) -> Unit) {
    val step = with(LocalDensity.current) { 24.dp.toPx() }
    var focused by remember { mutableStateOf(false) }
    Box(
        Modifier.fillMaxHeight().width(16.dp).testTag(tag)
            .semantics { contentDescription = "↔" }
            .pointerHoverIcon(PointerIcon(android.view.PointerIcon.TYPE_HORIZONTAL_DOUBLE_ARROW))
            .onFocusChanged { focused = it.isFocused }
            .onKeyEvent {
                val by = when (it.key) { Key.DirectionLeft -> -step; Key.DirectionRight -> step; else -> 0f }
                if (by != 0f) onDrag(if (it.type == KeyEventType.KeyDown) by else 0f)
                by != 0f
            }
            .focusable()
            .draggable(rememberDraggableState { onDrag(it) }, Orientation.Horizontal, onDragStopped = { onDrag(0f) }),
        contentAlignment = Alignment.Center,
    ) {
        Box(Modifier.width(4.dp).height(48.dp).clip(RoundedCornerShape(2.dp)).background(if (focused) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.outlineVariant))
    }
}

@Composable
private fun SideColumn(s: AppState, modifier: Modifier, threePanes: Boolean = false) {
    val f = s.fmt
    val list = s.list()
    val pinned = s.sel in s.pins
    val oc = s.cal.other()
    Surface(modifier, color = MaterialTheme.colorScheme.surfaceContainerLow, shape = RoundedCornerShape(24.dp)) {
      BoxWithConstraints {
        val wide = maxWidth >= 340.dp * LocalDensity.current.fontScale
        Column {
            // Weekday line carries Pin and the menu, so the big date always has the full width.
            Row(Modifier.padding(start = 20.dp, end = 4.dp, top = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(f.wday(s.sel), Modifier.weight(1f), style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.onSurfaceVariant)
                if (wide) {
                    OutlinedButton(onClick = { s.togglePin() }, modifier = Modifier.tourTarget(s, TourStep.Pin)) {
                        Icon(if (pinned) Icons.Filled.PushPin else Icons.Outlined.PushPin, null, Modifier.size(18.dp))
                        Spacer(Modifier.width(8.dp))
                        Text(if (pinned) f.t.unpin else f.t.pin, maxLines = 1)
                    }
                } else {
                    // A narrow side column keeps the weekday readable: the pin is an icon button.
                    FilledTonalIconToggleButton(checked = pinned, onCheckedChange = { s.togglePin() }, modifier = Modifier.tourTarget(s, TourStep.Pin)) {
                        Icon(if (pinned) Icons.Filled.PushPin else Icons.Outlined.PushPin, if (pinned) f.t.unpin else f.t.pin)
                    }
                }
                MoreMenu(s, tourStep = null)
            }
            Text(
                f.long(s.sel, s.cal), Modifier.padding(horizontal = 20.dp).tourTarget(s, TourStep.Day),
                style = MaterialTheme.typography.headlineMedium,
            )
            TextButton(onClick = { s.setCalendar(oc) }, modifier = Modifier.padding(start = 8.dp).tourTarget(s, TourStep.Other)) {
                Text(
                    f.long(s.sel, oc), Modifier.semantics { contentDescription = f.calName(oc) + ": " + f.long(s.sel, oc) },
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            DateNote(s, Modifier.padding(start = 20.dp, end = 20.dp, bottom = 8.dp))
            // Three panes: the day's own events first, then what comes after it.
            val onDay = if (threePanes) list.filter { it.date == s.sel } else emptyList()
            val later = if (threePanes) list.filter { it.date != s.sel } else list
            LazyColumn(Modifier.weight(1f).tourTarget(s, TourStep.Events)) {
                if (onDay.isNotEmpty()) {
                    item { SectionHeader(f.t.onThisDay, Modifier.padding(start = 4.dp)) }
                    items(onDay, key = { "d" + it.kind.name + it.id + it.date }) { ItemRow(s, it, compact = true) }
                    item { HorizontalDivider(Modifier.padding(horizontal = 20.dp, vertical = 4.dp)) }
                }
                item { SectionHeader(f.t.comingUp, Modifier.padding(start = 4.dp)) }
                if (list.isEmpty()) item { NothingComingUp(s) }
                items(later, key = { it.kind.name + it.id + it.date }) { ItemRow(s, it, compact = true) }
                item { SampleNote(s, Modifier.padding(12.dp)) }
            }
            FlowRow(Modifier.padding(12.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                if (threePanes) {
                    FilledTonalButton(onClick = { s.newEvent() }) {
                        Icon(Icons.Filled.Add, null, Modifier.size(18.dp))
                        Spacer(Modifier.width(8.dp))
                        Text(f.t.editorNew, maxLines = 1)
                    }
                }
                TextButton(onClick = { s.exporting = true }, modifier = Modifier.tourTarget(s, TourStep.Export)) {
                    Icon(Icons.Outlined.EventAvailable, null, Modifier.size(18.dp))
                    Spacer(Modifier.width(8.dp))
                    Text(f.t.addToCalendar)
                }
            }
        }
      }
    }
}

