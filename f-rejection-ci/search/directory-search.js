'use strict';

const MAX_PAGES = 10;
const MAX_TOTAL_PAGES = 200;
const MAX_KEYWORD = 40;

async function findStores({keyword, category, read, isCurrent, accepts, inCategory, continuation}) {
  const query = keyword.trim().toLowerCase();
  if (!query || query.length > MAX_KEYWORD) throw Error('INVALID_KEYWORD');
  const hits = new Map();
  const visited = new Set(continuation?.visited);
  const returned = new Set(continuation?.returned);
  let cursor = continuation?.cursor;
  let pages = continuation?.pages || 0;
  for (let index = 0; index < MAX_PAGES; index += 1) {
    if (!isCurrent()) return null;
    const params = {};
    if (category && !category.startsWith('local:')) params.category_id = category;
    if (cursor) params.after_id = cursor;
    const reply = await read(params);
    if (!isCurrent()) return null;
    if (!reply || !Array.isArray(reply.records) || reply.records.length > 50 ||
        typeof reply.has_more !== 'boolean' || !reply.records.every(accepts)) throw Error('INVALID_DIRECTORY');
    pages += 1;
    for (const record of reply.records) {
      if (record.is_demo || returned.has(record.id) || !inCategory(record, category)) continue;
      if (![record.name, record.category_name, record.description].some(
        field => typeof field === 'string' && field.toLowerCase().includes(query))) continue;
      hits.set(record.id, {
        id: record.id, name: record.name, category_name: record.category_name,
        platform_self_operated: record.platform_self_operated === true,
        platform_showcase: record.platform_showcase === true,
        scene: record.platform_self_operated === true ? record.scene : null,
      });
    }
    if (!reply.has_more) {
      if (reply.next_cursor !== null) throw Error('INVALID_CURSOR');
      return {records: Array.from(hits.values()), limited: false, continuation: null};
    }
    cursor = reply.next_cursor;
    if (typeof cursor !== 'string' || !/^[a-f0-9]{64}$/.test(cursor) || visited.has(cursor)) throw Error('INVALID_CURSOR');
    visited.add(cursor);
    if (pages >= MAX_TOTAL_PAGES) {
      return {records: Array.from(hits.values()), limited: true, continuation: null};
    }
    // Release matching results one server page at a time. Subsequent searches
    // resume at the cursor instead of accumulating a large setData payload.
    if (hits.size) break;
  }
  for (const id of hits.keys()) returned.add(id);
  return {records: Array.from(hits.values()), limited: true, continuation: {cursor, pages, visited, returned}};
}

module.exports = {MAX_KEYWORD, MAX_PAGES, findStores};
