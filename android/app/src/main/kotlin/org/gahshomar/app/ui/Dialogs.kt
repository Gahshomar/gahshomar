package org.gahshomar.app.ui

import android.content.Intent
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.ArrowDropDown
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.Checkbox
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ListItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.runtime.SideEffect
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.window.DialogWindowProvider
import androidx.core.view.WindowCompat
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.core.content.FileProvider
import org.gahshomar.core.CalendarKind
import org.gahshomar.core.CoreException
import org.gahshomar.core.EventProblem
import org.gahshomar.core.IcsOptions
import org.gahshomar.core.Lang
import org.gahshomar.core.MonthNames
import org.gahshomar.core.Weekday
import org.gahshomar.core.YearlyEvent
import org.gahshomar.core.addDays
import org.gahshomar.core.daysBetween
import org.gahshomar.core.maxMonthLength
import org.gahshomar.core.normalizeDigits
import org.gahshomar.core.occurrences
import org.gahshomar.core.validateEvent
import org.gahshomar.shared.defaultWeek
import org.gahshomar.shared.mainCalendar
import java.io.File
import java.time.ZoneOffset
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter

/** A full-screen dialog on phones, a centred one on big screens; title, close, and one action. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun AppDialog(
    title: String, closeLabel: String, onClose: () -> Unit, fullScreen: Boolean,
    action: (@Composable () -> Unit)? = null, bottom: (@Composable () -> Unit)? = null, content: @Composable ColumnScope.() -> Unit,
) {
    Dialog(onDismissRequest = onClose, properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = !fullScreen)) {
        // A dialog has its own window, whose clock and icons would stay white on the light page.
        val window = (LocalView.current.parent as? DialogWindowProvider)?.window
        val light = MaterialTheme.colorScheme.surface.luminance() > 0.5f
        if (fullScreen && window != null) SideEffect {
            WindowCompat.getInsetsController(window, window.decorView).run { isAppearanceLightStatusBars = light; isAppearanceLightNavigationBars = light }
        }
        val shape = if (fullScreen) RoundedCornerShape(0.dp) else RoundedCornerShape(28.dp)
        Surface(
            if (fullScreen) Modifier.fillMaxSize() else Modifier.width(560.dp).heightIn(max = 720.dp).padding(vertical = 24.dp),
            shape = shape, color = MaterialTheme.colorScheme.surfaceContainerHigh.takeIf { !fullScreen } ?: MaterialTheme.colorScheme.surface,
        ) {
            Scaffold(
                containerColor = androidx.compose.ui.graphics.Color.Transparent,
                topBar = {
                    TopAppBar(
                        title = { Text(title) },
                        navigationIcon = { IconButton(onClick = onClose) { Icon(Icons.Filled.Close, closeLabel) } },
                        actions = { action?.invoke() },
                        colors = androidx.compose.material3.TopAppBarDefaults.topAppBarColors(containerColor = androidx.compose.ui.graphics.Color.Transparent),
                    )
                },
                bottomBar = { bottom?.let { Box(Modifier.navigationBarsPadding()) { it() } } },
            ) { pad ->
                Column(Modifier.padding(pad).imePadding().verticalScroll(rememberScrollState()).padding(horizontal = 24.dp, vertical = 8.dp), content = content)
            }
        }
    }
}

@Composable
private fun DropField(label: String, value: String, modifier: Modifier = Modifier, menu: @Composable (close: () -> Unit) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box(modifier) {
        OutlinedTextField(
            value = value, onValueChange = {}, readOnly = true, label = { Text(label) }, singleLine = true,
            trailingIcon = { Icon(Icons.Filled.ArrowDropDown, null) }, modifier = Modifier.fillMaxWidth(),
        )
        // The whole field opens the menu.
        Box(Modifier.matchParentSize().clickable(role = Role.DropdownList) { open = true })
        DropdownMenu(open, { open = false }) { menu { open = false } }
    }
}

/** New or edit a yearly event. Events repeat every year on a Persian date. */
@Composable
fun EventEditor(s: AppState, editing: Editing, fullScreen: Boolean) {
    val f = s.fmt
    val t = f.t
    val ev = editing.event
    val isNew = editing.isNew
    var title by remember(ev) { mutableStateOf(if (isNew) "" else f.title(ev)) }
    var m by remember(ev) { mutableStateOf(ev.month.toInt()) }
    var d by remember(ev) { mutableStateOf(ev.day.toInt()) }
    var yText by remember(ev) { mutableStateOf(ev.year?.let { f.num(it) } ?: "") }
    var alarm by remember(ev) { mutableStateOf(ev.alarm.toInt()) }
    var note by remember(ev) { mutableStateOf(ev.note) }
    var err by remember(ev) { mutableStateOf("") }
    val evCal = ev.calendar
    val nDays = maxMonthLength(evCal, m.toUByte()).toInt()
    val day = minOf(d, nDays)
    val yv = normalizeDigits(yText).filter(Char::isDigit).take(4)
    val draft = ev.copy(
        title = title.trim().ifEmpty { "-" }, titleEn = null, sample = false, month = m.toUByte(), day = day.toUByte(),
        alarm = alarm.toByte(), note = note.trim(), year = yv.toIntOrNull(),
    )
    val problem = try { validateEvent(draft, s.today) } catch (e: CoreException) { EventProblem.BAD_YEAR }
    val badYear = problem == EventProblem.BAD_YEAR
    fun close() { s.editing = null }
    fun save() {
        val tt = title.trim()
        if (tt.isEmpty()) { err = t.needTitle; return }
        if (badYear) return
        // A sample keeps its two-language title while the user leaves the title alone; one the
        // user makes their own gets a fresh id, so it cannot clash with another device's example.
        val keep = ev.sample && !isNew && f.title(ev) == tt
        val id = if (ev.sample && !keep) "e" + java.lang.Long.toString(System.currentTimeMillis(), 36) else ev.id
        val rec = draft.copy(id = id, title = if (keep) ev.title else tt, titleEn = if (keep) ev.titleEn else null, sample = keep)
        val p = try { s.store.upsert(rec) } catch (e: CoreException) { EventProblem.BAD_DAY }
        when {
            p == null -> {
                if (id != ev.id) s.store.remove(ev.id)
                s.eventsChanged(); s.message = t.saved; close()
            }
            p == EventProblem.EMPTY_TITLE -> err = t.needTitle
            p == EventProblem.BAD_YEAR -> {}
            else -> err = t.badEvent
        }
    }
    BackHandler { close() }
    AppDialog(
        title = if (isNew) t.editorNew else t.editorEdit, closeLabel = t.cancel, onClose = ::close, fullScreen = fullScreen,
        action = { TextButton(onClick = ::save, modifier = Modifier.testTag("save")) { Text(t.save) } },
    ) {
        OutlinedTextField(
            title, { title = it.take(80); err = "" }, label = { Text(t.title) }, placeholder = { Text(t.titleHint) }, singleLine = true,
            isError = err.isNotEmpty(), supportingText = { if (err.isNotEmpty()) Text(err) },
            modifier = Modifier.fillMaxWidth().testTag("title"),
        )
        Text(t.repeatsOn, Modifier.padding(top = 8.dp, bottom = 4.dp), style = MaterialTheme.typography.titleSmall)
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            DropField(t.day, f.num(day), Modifier.weight(0.8f)) { close ->
                (1..nDays).forEach { n -> DropdownMenuItem(text = { Text(f.num(n)) }, onClick = { d = n; close() }) }
            }
            DropField(t.month, f.monthName(evCal, m), Modifier.weight(1.3f)) { close ->
                MonthGrid12(f, evCal, m, Modifier.width(312.dp).padding(horizontal = 8.dp)) { m = it; close() }
            }
            OutlinedTextField(
                yText, { yText = it.take(4) }, label = { Text(t.year) }, singleLine = true, isError = badYear,
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number), modifier = Modifier.weight(1f).testTag("year"),
            )
        }
        Text(
            if (badYear) t.badYear else t.yearHint, Modifier.padding(top = 4.dp, bottom = 12.dp), style = MaterialTheme.typography.bodySmall,
            color = if (badYear) MaterialTheme.colorScheme.error else MaterialTheme.colorScheme.onSurfaceVariant,
        )
        DropField(t.reminder, t.alarm(alarm), Modifier.fillMaxWidth()) { close ->
            listOf(-1, 0, 1, 3, 7).forEach { a -> DropdownMenuItem(text = { Text(t.alarm(a)) }, onClick = { alarm = a; close() }) }
        }
        Spacer(Modifier.size(12.dp))
        OutlinedTextField(note, { note = it.take(400) }, label = { Text(t.note) }, minLines = 2, modifier = Modifier.fillMaxWidth())
        Spacer(Modifier.size(16.dp))
        if (!badYear && (problem == null || problem == EventProblem.EMPTY_TITLE)) {
            val occ = occurrences(draft, s.today, addDays(s.today, 365 * 5)).take(4)
            if (occ.isNotEmpty()) {
                val g = { iso: String -> f.wshort(iso) + " " + f.long(iso, CalendarKind.GREGORIAN) }
                val first = occ.first()
                val age = f.years(first.ordinal)
                val rel = f.countdown(s.today, first.date, true)
                Card(colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.secondaryContainer), modifier = Modifier.fillMaxWidth()) {
                    Column(Modifier.padding(16.dp)) {
                        Text(t.next + ": " + g(first.date) + (if (age.isNotEmpty()) f.sep + age else "") + " ($rel)", style = MaterialTheme.typography.titleSmall)
                        if (occ.size > 1) Text(t.then + ": " + occ.drop(1).joinToString(f.sep) { g(it.date) }, style = MaterialTheme.typography.bodySmall)
                        if (evCal == CalendarKind.PERSIAN && m == 12 && day == 30) Text(t.clampNote, style = MaterialTheme.typography.bodySmall)
                    }
                }
            }
        }
        if (!isNew) {
            Spacer(Modifier.size(16.dp))
            TextButton(onClick = { s.store.remove(ev.id); s.eventsChanged(); s.message = t.deleted; close() }) {
                Text(t.delete, color = MaterialTheme.colorScheme.error)
            }
        }
        Spacer(Modifier.size(24.dp))
    }
}

/** Add to my calendar: an .ics file of the chosen events, each year's date as its own all-day event. */
@Composable
fun ExportScreen(s: AppState, fullScreen: Boolean) {
    val f = s.fmt
    val t = f.t
    val ctx = LocalContext.current
    val events = remember(s.rev) { s.store.book.events() }
    var picked by remember(s.rev) { mutableStateOf(events.map { it.id }.toSet()) }
    var years by remember { mutableStateOf(20) }
    var reminders by remember { mutableStateOf(true) }
    val stamp = remember { ZonedDateTime.now(ZoneOffset.UTC).format(DateTimeFormatter.ofPattern("yyyyMMdd'T'HHmmss'Z'")) }
    val ids = events.map { it.id }.filter { it in picked }
    val opts = IcsOptions(s.today, years.toUInt(), reminders, f.lang, f.names, stamp)
    val exp = if (ids.isEmpty()) null else s.store.book.exportIcs(ids, opts)
    val save = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("text/calendar")) { uri ->
        if (uri != null && exp != null) {
            val ok = runCatching { ctx.contentResolver.openOutputStream(uri)!!.use { it.write(exp.text.toByteArray()) } }.isSuccess
            s.message = if (ok) t.saved else t.saveFailed
            if (ok) s.exporting = false
        }
    }
    fun share() {
        exp ?: return
        val dir = File(ctx.cacheDir, "exports").apply { mkdirs() }
        val file = File(dir, "gahshomar.ics").apply { writeText(exp.text) }
        val uri = FileProvider.getUriForFile(ctx, ctx.packageName + ".files", file)
        val send = Intent(Intent.ACTION_SEND).setType("text/calendar").putExtra(Intent.EXTRA_STREAM, uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        ctx.startActivity(Intent.createChooser(send, t.addToCalendar))
    }
    BackHandler { s.exporting = false }
    AppDialog(
        title = t.exportTitle, closeLabel = t.close, onClose = { s.exporting = false }, fullScreen = fullScreen,
        bottom = {
            Column {
                HorizontalDivider()
                Row(Modifier.fillMaxWidth().padding(16.dp), horizontalArrangement = Arrangement.spacedBy(12.dp, Alignment.End)) {
                    OutlinedButton(onClick = ::share, enabled = exp != null) { Text(t.share) }
                    Button(onClick = { save.launch("gahshomar.ics") }, enabled = exp != null, modifier = Modifier.testTag("saveIcs")) { Text(t.saveIcs) }
                }
            }
        },
    ) {
        Text(t.exportIntro, style = MaterialTheme.typography.bodyMedium)
        SectionHeader(t.events, Modifier.padding(top = 8.dp))
        events.forEach { e ->
            val on = e.id in picked
            Row(
                Modifier.fillMaxWidth().toggleable(on, role = Role.Checkbox) { picked = if (it) picked + e.id else picked - e.id }.padding(vertical = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Checkbox(on, null)
                Spacer(Modifier.width(12.dp))
                Box(Modifier.size(10.dp).background(EventDotColor, CircleShape))
                Spacer(Modifier.width(12.dp))
                Column {
                    Text(f.title(e), style = MaterialTheme.typography.bodyLarge)
                    Text(f.every(e), style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
        }
        HorizontalDivider(Modifier.padding(vertical = 8.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(t.yearsAhead, Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge)
            DropField("", t.yearsN(f.num(years)), Modifier.width(160.dp)) { close ->
                listOf(5, 10, 20, 30, 50).forEach { n -> DropdownMenuItem(text = { Text(t.yearsN(f.num(n))) }, onClick = { years = n; close() }) }
            }
        }
        Row(Modifier.fillMaxWidth().toggleable(reminders, role = Role.Switch) { reminders = it }.padding(vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(t.includeReminders, Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge)
            Switch(reminders, null)
        }
        Text(
            if (exp == null) t.pickOne else t.exportSummary(f.num(exp.events.toInt()), f.num(exp.dates.toInt()), f.long(exp.until, s.cal) + " (" + f.long(exp.until, s.cal.let { if (it == CalendarKind.PERSIAN) CalendarKind.GREGORIAN else CalendarKind.PERSIAN }) + ")"),
            Modifier.padding(vertical = 8.dp), style = MaterialTheme.typography.titleSmall,
        )
        t.exportSteps.forEachIndexed { i, (a, b) ->
            Row(Modifier.padding(vertical = 3.dp)) {
                Text(f.num(i + 1), Modifier.width(24.dp), style = MaterialTheme.typography.bodySmall)
                Text(buildAnnotatedString { withStyle(SpanStyle(fontWeight = FontWeight.SemiBold)) { append(a) }; append(" "); append(b) }, style = MaterialTheme.typography.bodySmall)
            }
        }
        Spacer(Modifier.size(24.dp))
    }
}

/** Settings: language, week start, month names, occasions, backups, the tour. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SettingsScreen(s: AppState) {
    val f = s.fmt
    val t = f.t
    val ctx = LocalContext.current
    val p = s.prefs
    var choose by remember { mutableStateOf<String?>(null) }
    BackHandler { s.settings = false }
    val backup = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/json")) { uri ->
        if (uri != null) {
            val ok = runCatching { ctx.contentResolver.openOutputStream(uri)!!.use { it.write(s.store.book.toBackupJson().toByteArray()) } }.isSuccess
            s.message = if (ok) t.saved else t.saveFailed
        }
    }
    val restore = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) {
            s.message = try {
                val json = ctx.contentResolver.openInputStream(uri)!!.use { it.readBytes().decodeToString() }
                val n = s.store.book.mergeBackup(json)
                s.eventsChanged()
                t.backupAdded(f.num(n.toInt()))
            } catch (e: Exception) {
                t.backupBad
            }
        }
    }
    Scaffold(
        topBar = {
            TopAppBar(title = { Text(t.settings) }, navigationIcon = { IconButton(onClick = { s.settings = false }) { Icon(Icons.AutoMirrored.Filled.ArrowBack, t.back) } })
        },
    ) { pad ->
        Column(Modifier.padding(pad).verticalScroll(rememberScrollState()).testTag("settings")) {
            ListItem(headlineContent = { Text(t.language) }, supportingContent = { Text(if (p.lang == Lang.FA) "فارسی" else "English") }, modifier = Modifier.clickable { choose = "lang" })
            ListItem(headlineContent = { Text(t.weekStart) }, supportingContent = { Text(t.weekDays[weekIndex(p.week)]) }, modifier = Modifier.clickable { choose = "week" })
            ListItem(headlineContent = { Text(t.monthNames) }, supportingContent = { Text(if (p.names == MonthNames.AFGHAN) t.namesAfghan else t.namesIranian) }, modifier = Modifier.clickable { choose = "names" })
            HorizontalDivider()
            SectionHeader(t.show)
            ListItem(
                headlineContent = { Text(t.occasions) },
                leadingContent = { Box(Modifier.size(10.dp).background(OccasionDotColor, CircleShape)) },
                trailingContent = { Switch(p.occasions, null) },
                modifier = Modifier.toggleable(p.occasions, role = Role.Switch) { s.updatePrefs(p.copy(occasions = it)) },
            )
            HorizontalDivider()
            SectionHeader(t.yourEvents)
            ListItem(headlineContent = { Text(t.backupSave) }, modifier = Modifier.clickable { backup.launch("gahshomar-backup-" + s.today + ".json") })
            ListItem(headlineContent = { Text(t.backupRestore) }, modifier = Modifier.clickable { restore.launch(arrayOf("application/json", "text/plain", "application/octet-stream")) })
            Text(t.backupNote, Modifier.padding(horizontal = 16.dp, vertical = 8.dp), style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            HorizontalDivider()
            SectionHeader(t.help)
            ListItem(headlineContent = { Text(t.tourAgain) }, modifier = Modifier.clickable { s.settings = false; s.tab = Tab.Calendar; s.tour = TOUR_STEPS.first() })
            Text(
                t.fullName + " " + f.digits(appVersion(ctx)) + f.sep + "MIT", Modifier.padding(16.dp),
                style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
    when (choose) {
        "lang" -> ChoiceDialog(t.language, listOf("فارسی", "English"), if (p.lang == Lang.FA) 0 else 1, { choose = null }) { i ->
            val l = if (i == 0) Lang.FA else Lang.EN
            if (l != p.lang) s.updatePrefs(p.copy(lang = l, calendar = mainCalendar(l), week = defaultWeek(l)))
        }
        "week" -> ChoiceDialog(t.weekStart, t.weekDays, weekIndex(p.week), { choose = null }) { i ->
            s.updatePrefs(p.copy(week = listOf(Weekday.SATURDAY, Weekday.SUNDAY, Weekday.MONDAY)[i]))
        }
        "names" -> ChoiceDialog(t.monthNames, listOf(t.namesIranian, t.namesAfghan), if (p.names == MonthNames.AFGHAN) 1 else 0, { choose = null }) { i ->
            s.updatePrefs(p.copy(names = if (i == 1) MonthNames.AFGHAN else MonthNames.IRANIAN))
        }
    }
}

private fun weekIndex(w: Weekday) = when (w) { Weekday.SATURDAY -> 0; Weekday.SUNDAY -> 1; else -> 2 }

private fun appVersion(ctx: android.content.Context) =
    runCatching { ctx.packageManager.getPackageInfo(ctx.packageName, 0).versionName }.getOrNull() ?: ""

@Composable
private fun ChoiceDialog(title: String, options: List<String>, selected: Int, dismiss: () -> Unit, pick: (Int) -> Unit) {
    AlertDialog(
        onDismissRequest = dismiss, title = { Text(title) },
        text = {
            Column {
                options.forEachIndexed { i, o ->
                    Row(
                        Modifier.fillMaxWidth().selectable(i == selected, role = Role.RadioButton) { pick(i); dismiss() }.padding(vertical = 12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        RadioButton(i == selected, null)
                        Spacer(Modifier.width(16.dp))
                        Text(o, style = MaterialTheme.typography.bodyLarge)
                    }
                }
            }
        },
        confirmButton = {},
    )
}

