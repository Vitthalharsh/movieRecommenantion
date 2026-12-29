New-Item -ItemType Directory -Force -Path "lib\supabase", "app\auth\callback", "app\login", "app\api\recommendations", "app\dashboard" | Out-Null

@'
import { createBrowserClient } from '@supabase/ssr'

export function createClient() {
  return createBrowserClient(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY!
  )
}
'@ | Set-Content -Path "lib\supabase\client.ts" -Encoding UTF8

@'
import { createServerClient } from '@supabase/ssr'
import { cookies } from 'next/headers'

export async function createClient() {
  const cookieStore = await cookies()

  return createServerClient(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY!,
    {
      cookies: {
        getAll() {
          return cookieStore.getAll()
        },
        setAll(cookiesToSet) {
          try {
            cookiesToSet.forEach(({ name, value, options }) =>
              cookieStore.set(name, value, options)
            )
          } catch {
            // Ignored when called from Server Components.
          }
        },
      },
    }
  )
}
'@ | Set-Content -Path "lib\supabase\server.ts" -Encoding UTF8

@'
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
'@ | Set-Content -Path "lib\csv-parser.ts" -Encoding UTF8

@'
import { NextResponse } from 'next/server'
import { createClient } from '@/lib/supabase/server'

export async function GET(request: Request) {
  const { searchParams, origin } = new URL(request.url)
  const code = searchParams.get('code')
  const next = searchParams.get('next') ?? '/dashboard'

  if (code) {
    const supabase = await createClient()
    const { error } = await supabase.auth.exchangeCodeForSession(code)
    if (!error) {
      return NextResponse.redirect(`${origin}${next}`)
    }
  }

  return NextResponse.redirect(`${origin}/login?error=auth_failed`)
}
'@ | Set-Content -Path "app\auth\callback\route.ts" -Encoding UTF8

@'
'use client'

import { useState } from 'react'
import { useRouter } from 'next/navigation'
import { createClient } from '@/lib/supabase/client'

export default function LoginPage() {
  const router = useRouter()
  const supabase = createClient()
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [mode, setMode] = useState<'signin' | 'signup'>('signin')
  const [message, setMessage] = useState('')
  const [loading, setLoading] = useState(false)

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    setLoading(true)
    setMessage('')

    if (mode === 'signin') {
      const { error } = await supabase.auth.signInWithPassword({ email, password })
      setLoading(false)
      if (error) {
        setMessage(error.message)
        return
      }
      router.push('/dashboard')
      router.refresh()
    } else {
      const { error } = await supabase.auth.signUp({
        email,
        password,
        options: { emailRedirectTo: `${window.location.origin}/auth/callback` },
      })
      setLoading(false)
      if (error) {
        setMessage(error.message)
        return
      }
      setMessage('Account created. Check your email if confirmation is enabled, then sign in.')
    }
  }

  return (
    <main className="mx-auto max-w-sm p-6 space-y-4">
      <h1 className="text-2xl font-semibold">
        {mode === 'signin' ? 'Sign in' : 'Create account'}
      </h1>
      <form onSubmit={handleSubmit} className="space-y-3">
        <input
          type="email"
          required
          placeholder="Email"
          value={email}
          onChange={(e) => setEmail(e.target.value)}
          className="w-full rounded border px-3 py-2 text-sm"
        />
        <input
          type="password"
          required
          minLength={6}
          placeholder="Password"
          value={password}
          onChange={(e) => setPassword(e.target.value)}
          className="w-full rounded border px-3 py-2 text-sm"
        />
        <button
          type="submit"
          disabled={loading}
          className="w-full rounded border px-4 py-2 text-sm font-medium"
        >
          {loading ? 'Please wait...' : mode === 'signin' ? 'Sign in' : 'Sign up'}
        </button>
      </form>
      {message && <p className="text-sm">{message}</p>}
      <button
        type="button"
        onClick={() => setMode(mode === 'signin' ? 'signup' : 'signin')}
        className="text-xs underline"
      >
        {mode === 'signin' ? 'Need an account? Sign up' : 'Already have an account? Sign in'}
      </button>
    </main>
  )
}
'@ | Set-Content -Path "app\login\page.tsx" -Encoding UTF8

@'
import { NextResponse } from 'next/server'
import { createClient } from '@/lib/supabase/server'

export async function GET() {
  const supabase = await createClient()
  const {
    data: { user },
  } = await supabase.auth.getUser()

  if (!user) {
    return NextResponse.json({ error: 'Unauthorized' }, { status: 401 })
  }

  const { data: logs, error } = await supabase
    .from('movie_logs')
    .select('title, release_year, rating')
    .eq('user_id', user.id)

  if (error) {
    return NextResponse.json({ error: error.message }, { status: 500 })
  }

  const seen = new Set(
    (logs ?? []).map((row) => `${row.title.toLowerCase()}::${row.release_year ?? ''}`)
  )

  const apiKey = process.env.TMDB_API_KEY
  if (!apiKey) {
    return NextResponse.json({
      recommendations: [],
      note: 'Add TMDB_API_KEY in Vercel/local env to fetch posters and recommendations.',
    })
  }

  const isBearer = apiKey.length > 60
  const url = isBearer
    ? 'https://api.themoviedb.org/3/discover/movie?include_adult=false&sort_by=vote_average.desc&vote_count.gte=500&page=1'
    : `https://api.themoviedb.org/3/discover/movie?api_key=${encodeURIComponent(apiKey)}&include_adult=false&sort_by=vote_average.desc&vote_count.gte=500&page=1`

  const res = await fetch(url, {
    headers: isBearer ? { Authorization: `Bearer ${apiKey}` } : undefined,
    next: { revalidate: 3600 },
  })

  if (!res.ok) {
    return NextResponse.json({ error: 'TMDB request failed' }, { status: 502 })
  }

  const data = await res.json()
  const results = (data.results ?? [])
    .filter((m: { title?: string; release_date?: string }) => {
      const year = m.release_date?.slice(0, 4) ?? ''
      return !seen.has(`${(m.title ?? '').toLowerCase()}::${year}`)
    })
    .slice(0, 12)

  return NextResponse.json({ loggedCount: logs?.length ?? 0, recommendations: results })
}
'@ | Set-Content -Path "app\api\recommendations\route.ts" -Encoding UTF8

@'
'use client'

import { useState } from 'react'
import { createClient } from '@/lib/supabase/client'
import { parseWatchHistoryCsv } from '@/lib/csv-parser'

type TmdbMovie = {
  id: number
  title: string
  release_date?: string
  vote_average?: number
  poster_path?: string | null
  overview?: string
}

export default function DashboardPage() {
  const supabase = createClient()
  const [status, setStatus] = useState('')
  const [recs, setRecs] = useState<TmdbMovie[]>([])
  const [loading, setLoading] = useState(false)

  async function handleFileUpload(e: React.ChangeEvent<HTMLInputElement>) {
    const file = e.target.files?.[0]
    if (!file) return

    setLoading(true)
    setStatus('Parsing CSV...')

    const {
      data: { user },
    } = await supabase.auth.getUser()

    if (!user) {
      setStatus('Please sign in first at /login.')
      setLoading(false)
      return
    }

    const text = await file.text()
    const parsed = parseWatchHistoryCsv(text)
    if (parsed.length === 0) {
      setStatus('No valid movie rows found in CSV.')
      setLoading(false)
      return
    }

    const payload = parsed.map((row) => ({
      user_id: user.id,
      ...row,
    }))

    const { error } = await supabase
      .from('movie_logs')
      .upsert(payload, { onConflict: 'user_id,title,release_year', ignoreDuplicates: true })

    setLoading(false)
    if (error) {
      setStatus(`Upload failed: ${error.message}`)
    } else {
      setStatus(`Imported ${parsed.length} rows.`)
      await loadRecommendations()
    }
  }

  async function loadRecommendations() {
    setLoading(true)
    const res = await fetch('/api/recommendations')
    const data = await res.json()
    setLoading(false)
    if (!res.ok) {
      setStatus(data.error ?? 'Could not load recommendations.')
      return
    }
    setRecs(data.recommendations ?? [])
    if (data.note) setStatus(data.note)
  }

  return (
    <main className="mx-auto max-w-4xl p-6 space-y-6">
      <div className="flex flex-wrap items-center justify-between gap-4">
        <div>
          <h1 className="text-2xl font-semibold">Watch History & Picks</h1>
          <p className="text-sm text-neutral-500">
            Upload a Letterboxd or IMDb CSV export to get fresh recommendations.
          </p>
        </div>
        <button
          onClick={loadRecommendations}
          disabled={loading}
          className="rounded border px-4 py-2 text-sm font-medium"
        >
          {loading ? 'Loading...' : 'Refresh Picks'}
        </button>
      </div>

      <label className="block rounded border border-dashed p-6 text-center cursor-pointer">
        <span className="text-sm font-medium">Choose Letterboxd or IMDb CSV</span>
        <input type="file" accept=".csv,text/csv" onChange={handleFileUpload} className="hidden" />
      </label>

      {status && <p className="text-sm">{status}</p>}

      <section className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 gap-4">
        {recs.map((movie) => (
          <article key={movie.id} className="rounded border p-2 space-y-1">
            {movie.poster_path && (
              <img
                src={`https://image.tmdb.org/t/p/w342${movie.poster_path}`}
                alt={movie.title}
                className="w-full rounded object-cover aspect-[2/3]"
              />
            )}
            <h2 className="text-sm font-medium line-clamp-1">{movie.title}</h2>
            <p className="text-xs text-neutral-500">
              {movie.release_date?.slice(0, 4) ?? '—'} · ★ {movie.vote_average?.toFixed(1) ?? '—'}
            </p>
          </article>
        ))}
      </section>
    </main>
  )
}
'@ | Set-Content -Path "app\dashboard\page.tsx" -Encoding UTF8

Write-Host "All files created successfully!" -ForegroundColor Green