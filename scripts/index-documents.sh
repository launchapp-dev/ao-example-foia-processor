#!/usr/bin/env bash
# index-documents.sh — Indexes the document corpus for FOIA search
# Creates data/document-index.json with metadata for each document

set -euo pipefail

CORPUS_DIR="data/document-corpus"
INDEX_FILE="data/document-index.json"

echo "Indexing document corpus in ${CORPUS_DIR}..."

# Build the index as a JSON array
cat > "${INDEX_FILE}" << 'JSONSTART'
{
  "indexed_at": "TIMESTAMP_PLACEHOLDER",
  "corpus_dir": "data/document-corpus",
  "documents": [
JSONSTART

# Replace the timestamp placeholder
sed -i.bak "s/TIMESTAMP_PLACEHOLDER/$(date -u +%Y-%m-%dT%H:%M:%SZ)/" "${INDEX_FILE}"
rm -f "${INDEX_FILE}.bak"

# Collect document metadata
first=true
for filepath in "${CORPUS_DIR}"/*.md "${CORPUS_DIR}"/*.txt "${CORPUS_DIR}"/*.json 2>/dev/null; do
  [ -f "$filepath" ] || continue

  filename=$(basename "$filepath")
  doc_id="${filename%.*}"
  size=$(wc -c < "$filepath" | tr -d ' ')
  modified=$(date -r "$filepath" -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || stat -c "%Y" "$filepath" 2>/dev/null || echo "unknown")

  # Extract first non-empty, non-markdown-header line as title approximation
  title=$(grep -m1 "^[A-Z]" "$filepath" 2>/dev/null | head -c 120 || echo "$doc_id")

  if [ "$first" = true ]; then
    first=false
  else
    printf "," >> "${INDEX_FILE}"
  fi

  cat >> "${INDEX_FILE}" << DOCJSON

    {
      "document_id": "${doc_id}",
      "file_path": "${filepath}",
      "filename": "${filename}",
      "size_bytes": ${size},
      "title": $(echo "$title" | python3 -c "import json,sys; print(json.dumps(sys.stdin.read().strip()))" 2>/dev/null || echo "\"${doc_id}\"")
    }
DOCJSON
done

cat >> "${INDEX_FILE}" << 'JSONEND'
  ]
}
JSONEND

doc_count=$(grep -c '"document_id"' "${INDEX_FILE}" || echo 0)
echo "Index complete: ${doc_count} documents indexed to ${INDEX_FILE}"
