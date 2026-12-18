// Save a text file on this device. Nothing leaves it.
// On gahshomar.org this is a plain browser download. Inside the review copy on claude.ai
// (a sandboxed page, where plain downloads are blocked) it asks the page host to save it.
type Host = { use(name: string): Promise<{ save(f: { filename: string; data: string }): Promise<unknown> } | null> };

export async function saveFile(name: string, text: string): Promise<boolean> {
  const host = (window as unknown as { claude?: Host }).claude;
  if (host?.use) {
    try {
      const dl = await host.use('downloads');
      if (dl) { await dl.save({ filename: name, data: text }); return true; }
    } catch {
      return false;
    }
  }
  try {
    const a = document.createElement('a');
    a.href = URL.createObjectURL(new Blob([text], { type: name.endsWith('.ics') ? 'text/calendar' : 'application/json' }));
    a.download = name;
    document.body.append(a);
    a.click();
    setTimeout(() => { URL.revokeObjectURL(a.href); a.remove(); }, 1000);
    return true;
  } catch {
    return false;
  }
}
