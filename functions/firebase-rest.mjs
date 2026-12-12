export function createFirestoreClient({ projectId, fetchImpl = fetch }) {
  const origin = process.env.FIRESTORE_EMULATOR_HOST
    ? `http://${process.env.FIRESTORE_EMULATOR_HOST}` : 'https://firestore.googleapis.com';
  const base = `${origin}/v1/projects/${encodeURIComponent(projectId)}/databases/(default)/documents`;
  function decode(value) {
    if (value?.stringValue !== undefined) return value.stringValue;
    if (value?.booleanValue !== undefined) return value.booleanValue;
    if (value?.arrayValue) return (value.arrayValue.values ?? []).map(decode);
    if (value?.mapValue) return fields(value.mapValue.fields);
    return null;
  }
  function fields(value = {}) {
    return Object.fromEntries(Object.entries(value).map(([key, item]) => [key, decode(item)]));
  }
  async function read(collection, id, token) {
    const response = await fetchImpl(`${base}/${collection}/${encodeURIComponent(id)}`, {
      headers: { Authorization: `Bearer ${token}` },
      signal: AbortSignal.timeout(10000),
      redirect: 'error',
    });
    if (response.status === 404) return null;
    if (!response.ok) throw new Error('Firestore access failed');
    return fields((await response.json()).fields);
  }
  return {
    readProfile: (uid, token) => read('users', uid, token),
    readVerification: (uid, token) => read('ownerVerifications', uid, token),
    async ownsTicketPhoto(uid, url, token) {
      const response = await fetchImpl(`${base}:runQuery`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
        signal: AbortSignal.timeout(10000),
        redirect: 'error',
        body: JSON.stringify({
          structuredQuery: {
            from: [{ collectionId: 'tickets' }],
            where: { compositeFilter: { op: 'AND', filters: [
              { fieldFilter: { field: { fieldPath: 'ownerId' }, op: 'EQUAL', value: { stringValue: uid } } },
              { fieldFilter: { field: { fieldPath: 'imageUrls' }, op: 'ARRAY_CONTAINS', value: { stringValue: url } } },
            ] } },
            limit: 1,
          },
        }),
      });
      if (!response.ok) throw new Error('Firestore query failed');
      const results = await response.json();
      return results.some((result) => result.document &&
        fields(result.document.fields).ownerId === uid &&
        fields(result.document.fields).imageUrls?.includes(url));
    },
  };
}
