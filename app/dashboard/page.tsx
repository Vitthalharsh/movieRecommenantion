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
              {movie.release_date?.slice(0, 4) ?? 'â€”'} Â· â˜… {movie.vote_average?.toFixed(1) ?? 'â€”'}
            </p>
          </article>
        ))}
      </section>
    </main>
  )
}
