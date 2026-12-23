export function formatINR(amount) {
  const num = Number(amount || 0);
  return '₹' + num.toLocaleString('en-IN');
}

export function formatDateIST(isoString, includeTime = false) {
  if (!isoString) return '—';
  let date;
  if (typeof isoString === 'object') {
    if (typeof isoString.toDate === 'function') {
      date = isoString.toDate();
    } else if (typeof isoString.seconds === 'number') {
      date = new Date(isoString.seconds * 1000);
    } else if (typeof isoString._seconds === 'number') {
      date = new Date(isoString._seconds * 1000);
    } else {
      return '—';
    }
  } else {
    date = new Date(isoString);
  }
  if (Number.isNaN(date.getTime())) return String(isoString);
  const opts = {
    timeZone: 'Asia/Kolkata',
    day: '2-digit',
    month: 'short',
    year: 'numeric',
  };
  if (includeTime) {
    opts.hour = '2-digit';
    opts.minute = '2-digit';
  }
  return new Intl.DateTimeFormat('en-IN', opts).format(date);
}

export function getLastNMonths(count = 12) {
  // Shift current UTC instant by +05:30 so month boundaries match Asia/Kolkata (IST).
  const istNow = new Date(Date.now() + 5.5 * 60 * 60 * 1000);
  const res = [];
  for (let i = 0; i < count; i += 1) {
    const d = new Date(Date.UTC(istNow.getUTCFullYear(), istNow.getUTCMonth() - i, 1));
    const yyyy = d.getUTCFullYear();
    const mm = String(d.getUTCMonth() + 1).padStart(2, '0');
    const label = new Intl.DateTimeFormat('en-IN', {
      timeZone: 'Asia/Kolkata',
      month: 'short',
      year: 'numeric',
    }).format(d);
    res.push({ value: `${yyyy}-${mm}`, label });
  }
  return res;
}

export function debounce(fn, wait = 300) {
  let timer = null;
  return (...args) => {
    clearTimeout(timer);
    timer = setTimeout(() => fn(...args), wait);
  };
}

export function escapeHtml(str) {
  return String(str ?? '')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');
}

export function downloadCsvText(filename, csvText) {
  const blob = new Blob([csvText], { type: 'text/csv;charset=utf-8;' });
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url;
  a.download = filename;
  document.body.appendChild(a);
  a.click();
  a.remove();
  URL.revokeObjectURL(url);
}
