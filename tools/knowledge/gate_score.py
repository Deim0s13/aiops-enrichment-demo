"""Scores a knowledge document against an incident's description, as the enrichment service's relevance
gate does (DD27), for authors checking that a new runbook will be found. It runs inside the enrichment
service's pod, which holds the embedding model, reading the document from standard input:

  oc -n aiops-enrichment exec -i deploy/enrichment -- python3 -c "$(cat tools/knowledge/gate_score.py)" \
    "data volume is more than 75% full" < knowledge/runbooks/KB-RB-026-payments-db-wal-held-by-replication-slot.md

The description is the incident's short description with the service's name taken out, as the gate
asks it. Prints each searchable passage's score, best first, and whether the document passes.
"""

import math
import sys

from app import knowledge, retrieval


def main() -> None:
    description = " ".join(sys.argv[1:]).strip()
    if not description:
        sys.exit("Give the incident's description, without the service's name, as the argument.")
    meta, body = knowledge.parse_document(sys.stdin.read(), "stdin")
    passages = [p for p in knowledge.split_passages(meta, body) if not p.section.startswith(retrieval.SKIP_SECTIONS)]
    embedder = knowledge.Embedder()
    query = embedder.query(description)
    vectors = embedder.passages([p.text for p in passages])

    def cosine(a, b):
        return sum(x * y for x, y in zip(a, b)) / (math.sqrt(sum(x * x for x in a)) * math.sqrt(sum(y * y for y in b)))

    scored = sorted(((cosine(query, v), p.id) for p, v in zip(passages, vectors)), reverse=True)
    for score, pid in scored:
        print(f"{score:.3f}  {pid}")
    best = scored[0][0] if scored else 0.0
    verdict = "passes" if best >= retrieval.DOCUMENT_GATE else "does not pass"
    print(f"{meta['id']} {verdict} the gate: best {best:.3f}, needs {retrieval.DOCUMENT_GATE:.2f}")


main()
