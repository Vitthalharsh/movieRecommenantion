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
