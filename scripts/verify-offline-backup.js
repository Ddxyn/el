/* eslint-disable @typescript-eslint/no-require-imports */
const fs = require('node:fs')

function readJson(filePath) {
  return JSON.parse(fs.readFileSync(filePath, 'utf8'))
}

function rows(data, key) {
  return Array.isArray(data[key]) ? data[key] : []
}

function numberValue(value) {
  if (typeof value === 'number') return value
  if (typeof value === 'string') return Number.parseFloat(value) || 0
  return 0
}

function intValue(value) {
  if (typeof value === 'number') return Math.trunc(value)
  if (typeof value === 'string') return Number.parseInt(value, 10) || 0
  return 0
}

function calculateOfflineTotals(data) {
  const supirByData = new Map()
  const pemanenByData = new Map()
  const pengeluaranByData = new Map()

  for (const row of rows(data, 'supir_tonase')) {
    const id = String(row.data_harian_id || '')
    supirByData.set(id, (supirByData.get(id) || 0) + numberValue(row.tonase))
  }

  for (const row of rows(data, 'pemanen_tandan')) {
    const id = String(row.data_harian_id || '')
    pemanenByData.set(id, (pemanenByData.get(id) || 0) + intValue(row.jumlah_tandan))
  }

  for (const row of rows(data, 'pengeluaran')) {
    const id = String(row.data_harian_id || '')
    pengeluaranByData.set(id, (pengeluaranByData.get(id) || 0) + numberValue(row.jumlah))
  }

  let totalPemasukan = 0
  let totalPengeluaran = 0
  let totalTonase = 0
  let totalTandan = 0

  for (const row of rows(data, 'data_harian')) {
    const id = String(row.id || '')
    const tonase = supirByData.get(id) || 0
    const pemasukan = tonase * numberValue(row.harga_per_kg)

    totalTonase += tonase
    totalPemasukan += pemasukan
    totalPengeluaran += pengeluaranByData.get(id) || 0
    totalTandan += pemanenByData.get(id) || 0
  }

  return {
    data_harian: rows(data, 'data_harian').length,
    supir_tonase: rows(data, 'supir_tonase').length,
    pemanen_tandan: rows(data, 'pemanen_tandan').length,
    pengeluaran: rows(data, 'pengeluaran').length,
    total_tonase: totalTonase,
    total_pemasukan: totalPemasukan,
    total_pengeluaran: totalPengeluaran,
    keuntungan: totalPemasukan - totalPengeluaran,
    total_tandan: totalTandan,
  }
}

function calculateWebTotals(data) {
  const supir = rows(data, 'supir_tonase')
  const pemanen = rows(data, 'pemanen_tandan')
  const pengeluaran = rows(data, 'pengeluaran')

  const viewRows = rows(data, 'data_harian').map((dh) => {
    const id = String(dh.id || '')
    const totalTonase = supir
      .filter((row) => String(row.data_harian_id || '') === id)
      .reduce((sum, row) => sum + numberValue(row.tonase), 0)
    const totalPengeluaran = pengeluaran
      .filter((row) => String(row.data_harian_id || '') === id)
      .reduce((sum, row) => sum + numberValue(row.jumlah), 0)
    const totalTandan = pemanen
      .filter((row) => String(row.data_harian_id || '') === id)
      .reduce((sum, row) => sum + intValue(row.jumlah_tandan), 0)
    const totalPemasukan = totalTonase * numberValue(dh.harga_per_kg)

    return {
      total_tonase: totalTonase,
      total_pemasukan: totalPemasukan,
      total_pengeluaran: totalPengeluaran,
      keuntungan: totalPemasukan - totalPengeluaran,
      total_tandan: totalTandan,
    }
  })

  return {
    data_harian: rows(data, 'data_harian').length,
    supir_tonase: supir.length,
    pemanen_tandan: pemanen.length,
    pengeluaran: pengeluaran.length,
    total_tonase: viewRows.reduce((sum, row) => sum + row.total_tonase, 0),
    total_pemasukan: viewRows.reduce((sum, row) => sum + row.total_pemasukan, 0),
    total_pengeluaran: viewRows.reduce((sum, row) => sum + row.total_pengeluaran, 0),
    keuntungan: viewRows.reduce((sum, row) => sum + row.keuntungan, 0),
    total_tandan: viewRows.reduce((sum, row) => sum + row.total_tandan, 0),
  }
}

function duplicateDates(data) {
  const counts = new Map()
  for (const row of rows(data, 'data_harian')) {
    const tanggal = String(row.tanggal || '')
    counts.set(tanggal, (counts.get(tanggal) || 0) + 1)
  }
  return Array.from(counts.entries())
    .filter(([, count]) => count > 1)
    .map(([tanggal, count]) => ({ tanggal, count }))
}

function parseExpected(args) {
  const expected = {}
  for (const arg of args) {
    const match = arg.match(/^--expect-([a-z_]+)=(.+)$/)
    if (match) expected[match[1]] = Number(match[2])
  }
  return expected
}

const [, , filePath, ...args] = process.argv
if (!filePath) {
  console.error('Usage: node scripts/verify-offline-backup.js <backup.json> [--expect-total_pemasukan=...]')
  process.exit(1)
}

const data = readJson(filePath)
const offlineTotals = calculateOfflineTotals(data)
const webTotals = calculateWebTotals(data)
const expected = parseExpected(args)
const failures = []

for (const [key, expectedValue] of Object.entries(expected)) {
  if (offlineTotals[key] !== expectedValue) {
    failures.push(`${key}: expected ${expectedValue}, got ${offlineTotals[key]}`)
  }
}

for (const key of Object.keys(offlineTotals)) {
  if (offlineTotals[key] !== webTotals[key]) {
    failures.push(`${key}: offline ${offlineTotals[key]}, web ${webTotals[key]}`)
  }
}

console.log(JSON.stringify({
  offline: offlineTotals,
  web: webTotals,
  duplicate_dates: duplicateDates(data),
}, null, 2))

if (failures.length > 0) {
  console.error(failures.join('\n'))
  process.exit(1)
}
