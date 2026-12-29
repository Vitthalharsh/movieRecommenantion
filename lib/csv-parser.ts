export type ParsedMovieLog = {
  source: 'letterboxd' | 'imdb'
  title: string
  release_year: number | null
  rating: number | null
  watched_date: string | null
}

function splitCsvLine(line: string): string[] {
  const out: string[] = []
  let current = ''
  let inQuotes = false

  for (let i = 0; i < line.length; i++) {
    const ch = line[i]
    if (ch === '"') {
      if (inQuotes && line[i + 1] === '"') {
        current += '"'
        i++
      } else {
        inQuotes = !inQuotes
      }
    } else if (ch === ',' && !inQuotes) {
      out.push(current.trim())
      current = ''
    } else {
      current += ch
    }
  }
  out.push(current.trim())
  return out
}

export function parseWatchHistoryCsv(csvText: string): ParsedMovieLog[] {
  const lines = csvText
    .split(/\r?\n/)
    .map((l) => l.trim())
    .filter(Boolean)

  if (lines.length < 2) return []

  const headers = splitCsvLine(lines[0]).map((h) => h.toLowerCase())
  const isLetterboxd = headers.includes('name') && headers.includes('year')
  const source: 'letterboxd' | 'imdb' = isLetterboxd ? 'letterboxd' : 'imdb'

  const titleIdx = isLetterboxd ? headers.indexOf('name') : headers.indexOf('title')
  const yearIdx = headers.indexOf('year')
  const ratingIdx = isLetterboxd
    ? headers.indexOf('rating')
    : headers.indexOf('your rating')
  const dateIdx = isLetterboxd
    ? headers.indexOf('date')
    : headers.indexOf('date rated')

  const rows: ParsedMovieLog[] = []

  for (let i = 1; i < lines.length; i++) {
    const cols = splitCsvLine(lines[i])
    const title = titleIdx >= 0 ? cols[titleIdx] : ''
    if (!title) continue

    const rawYear = yearIdx >= 0 ? Number(cols[yearIdx]) : NaN
    const release_year = Number.isFinite(rawYear) && rawYear > 1800 ? rawYear : null

    const rawRating = ratingIdx >= 0 ? Number(cols[ratingIdx]) : NaN
    const rating = Number.isFinite(rawRating) && rawRating > 0 ? rawRating : null

    const watched_date = dateIdx >= 0 && cols[dateIdx] ? cols[dateIdx] : null

    rows.push({ source, title, release_year, rating, watched_date })
  }

  return rows
}
