package org.gahshomar.app.ui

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
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import org.gahshomar.shared.TourStep
import org.gahshomar.shared.other

/** The app: phones get Calendar and Pinned tabs; big screens the board (month and pinned
 *  dates on one side, the selected day and what is coming on the other). */
/** Smallest month column and side column of the board, and so the smallest window for it. */
val MAIN_MIN = 460.dp
val SIDE_MIN = 280.dp
val BOARD_MIN = 840.dp

@Composable
fun GahshomarApp(s: AppState) {
    val snack = remember { SnackbarHostState() }
    // One-shot: the message is taken before it shows, so a rotation, language or theme change
    // (which recreates the screen) does not show it again.
    LaunchedEffect(Unit) {
        androidx.compose.runtime.snapshotFlow { s.message }.collect { m ->
            if (m != null) {
                s.message = null
                snack.showSnackbar(m)
            }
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
            else -> Phone(s, snack)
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
private fun Phone(s: AppState, snack: SnackbarHostState) {
    val f = s.fmt
    val list = s.list()
    val listState = rememberLazyListState()
    LaunchedEffect(s.tour) { if (s.tour != null && s.tour != TourStep.Events) listState.scrollToItem(0) }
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
            NavigationBar {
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
            if (s.tab == Tab.Calendar) {
                // Short phones: it folds to its icon once the list moves, so it covers less.
                val tall = androidx.compose.ui.platform.LocalConfiguration.current.screenHeightDp >= 700
                ExtendedFloatingActionButton(
                    onClick = { s.newEvent() }, icon = { Icon(Icons.Filled.Add, f.t.newEvent) }, text = { Text(f.t.newEvent) },
                    expanded = tall || !listState.canScrollBackward,
                    modifier = Modifier.tourTarget(s, TourStep.New),
                )
            }
        },
        snackbarHost = { SnackbarHost(snack) },
    ) { pad ->
        if (s.tab == Tab.Calendar) {
            LazyColumn(Modifier.fillMaxSize().padding(pad).testTag("calendar"), state = listState, contentPadding = PaddingValues(bottom = 88.dp)) {
                item { QuickNav(s, Modifier.padding(start = 12.dp, end = 4.dp)) }
                item { MonthGridView(s, modifier = Modifier.padding(horizontal = 8.dp)) }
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
            Column(Modifier.fillMaxSize().padding(pad).verticalScroll(rememberScrollState())) {
                PinnedList(s, table = false, modifier = Modifier.padding(end = 8.dp))
            }
        }
    }
}

/** Big screens: rail; month and pinned dates; a resizable side column with the selected day. */
@Composable
private fun Board(s: AppState, snack: SnackbarHostState) {
    val f = s.fmt
    val density = LocalDensity.current
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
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
                var side by remember { mutableFloatStateOf(s.store.sideWidth.takeIf { it > 0f } ?: 360f) }
                val sideMax = (total - MAIN_MIN - 16.dp).value.coerceAtLeast(SIDE_MIN.value)
                val sideDp = side.coerceIn(SIDE_MIN.value, sideMax)
                Row(Modifier.fillMaxSize()) {
                    Column(Modifier.weight(1f).fillMaxHeight().verticalScroll(rememberScrollState()).padding(start = 8.dp, end = 8.dp, top = 8.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            CalendarSwitch(s, Modifier.width(320.dp))
                        }
                        QuickNav(s) { Spacer(Modifier.width(8.dp)); TodayButton(s) }
                        MonthGridView(s, cellHeight = 52.dp)
                        Spacer(Modifier.height(12.dp))
                        Surface(color = MaterialTheme.colorScheme.surfaceContainerLow, shape = RoundedCornerShape(16.dp), modifier = Modifier.fillMaxWidth().tourTarget(s, TourStep.Pins)) {
                            Column(Modifier.padding(8.dp)) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Icon(Icons.Outlined.PushPin, null, Modifier.padding(start = 8.dp).size(18.dp), tint = MaterialTheme.colorScheme.primary)
                                    Text(f.t.pins, Modifier.padding(horizontal = 8.dp), style = MaterialTheme.typography.titleSmall)
                                    if (s.pins.isNotEmpty()) Badge(containerColor = MaterialTheme.colorScheme.secondaryContainer) { Text(f.num(s.pins.size)) }
                                    Spacer(Modifier.weight(1f))
                                    if (s.pins.isNotEmpty()) TextButton(onClick = { s.setPinOrder(emptyList()) }) { Text(f.t.clearAll) }
                                }
                                // The table needs its columns' room; narrower, the pins are a list.
                                BoxWithConstraints { PinnedList(s, table = maxWidth >= 520.dp) }
                            }
                        }
                        Spacer(Modifier.height(16.dp))
                    }
                    // The divider: drag (or use the keyboard's arrows on it) to resize the side column.
                    Box(
                        Modifier.fillMaxHeight().width(16.dp).testTag("divider")
                            .semantics { contentDescription = "↔" }
                            .draggable(
                                rememberDraggableState { d ->
                                    val dp = with(density) { d.toDp().value }
                                    side = (sideDp + if (rtl) dp else -dp).coerceIn(SIDE_MIN.value, sideMax)
                                },
                                Orientation.Horizontal,
                                onDragStopped = { s.store.sideWidth = side },
                            ),
                        contentAlignment = Alignment.Center,
                    ) {
                        Box(Modifier.width(4.dp).height(48.dp).clip(RoundedCornerShape(2.dp)).background(MaterialTheme.colorScheme.outlineVariant))
                    }
                    SideColumn(s, Modifier.width(sideDp.dp).fillMaxHeight().padding(end = 12.dp, top = 8.dp, bottom = 12.dp))
                }
            }
        }
    }
}

@Composable
private fun SideColumn(s: AppState, modifier: Modifier) {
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
                Text(f.calName(oc) + " · " + f.long(s.sel, oc), color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            SectionHeader(f.t.comingUp, Modifier.padding(start = 4.dp))
            LazyColumn(Modifier.weight(1f).tourTarget(s, TourStep.Events)) {
                if (list.isEmpty()) item { NothingComingUp(s) }
                items(list, key = { it.kind.name + it.id + it.date }) { ItemRow(s, it, compact = true) }
                item { SampleNote(s, Modifier.padding(12.dp)) }
            }
            TextButton(onClick = { s.exporting = true }, modifier = Modifier.padding(12.dp).tourTarget(s, TourStep.Export)) {
                Icon(Icons.Outlined.EventAvailable, null, Modifier.size(18.dp))
                Spacer(Modifier.width(8.dp))
                Text(f.t.addToCalendar)
            }
        }
      }
    }
}

