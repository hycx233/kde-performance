.pragma library

const units = ["B/s", "KiB/s", "MiB/s", "GiB/s", "TiB/s"]

function level(bytes) {
    return Math.min(units.length - 1, Math.floor(Math.log2(Math.max(1, bytes)) / 10))
}

function format(bytes) {
    const i = level(bytes)
    const value = bytes / 1024 ** i
    const text = value.toFixed(i === 0 ? 0 : value < 10 ? 2 : 1)
    if (Number(text) === 1024 && i < units.length - 1) return "1.00 " + units[i + 1]
    return text + " " + units[i]
}

// Round up in the displayed unit, keeping both half and quarter ticks readable.
function ceiling(peak) {
    const i = level(peak)
    const scale = 1024 ** i
    const max = Math.max(4, peak) / scale
    const base = 10 ** Math.floor(Math.log10(max))
    const steps = [1, 1.2, 1.6, 2, 2.4, 3, 4, 5, 6, 8, 10]
    const top = base * steps.find(step => step * base >= max)
    if (top >= 1000 && i < units.length - 1) return scale * 1024
    return i === 0 ? Math.ceil(top / 4) * 4 : scale * top
}
