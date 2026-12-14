"""Small demo backend that sits behind the APISIX gateway.

The gateway enforces authentication. The backend only declares the API key
in its OpenAPI schema so the Swagger "Authorize" button can send it.
"""

from fastapi import Depends, FastAPI, HTTPException, Query
from fastapi.security import APIKeyHeader
from pydantic import BaseModel

app = FastAPI(
    title="Parts Demo API",
    version="1.0.0",
    description="Demo API protected by an Apache APISIX gateway (key-auth).",
    docs_url="/docs",
    openapi_url="/openapi.json",
    redoc_url=None,
)

# Documentation only: APISIX checks the key and removes it before forwarding.
api_key_header = APIKeyHeader(name="apikey", auto_error=False)


class Part(BaseModel):
    id: int
    code: str
    name: str
    category: str


PARTS = [
    Part(id=1, code="BRK-1001", name="Front brake pad set", category="brakes"),
    Part(id=2, code="BRK-1002", name="Rear brake disc", category="brakes"),
    Part(id=3, code="FLT-2001", name="Oil filter", category="filters"),
    Part(id=4, code="FLT-2002", name="Air filter", category="filters"),
    Part(id=5, code="ENG-3001", name="Timing belt kit", category="engine"),
    Part(id=6, code="ENG-3002", name="Spark plug", category="engine"),
]


@app.get("/health", tags=["system"])
def health() -> dict:
    return {"status": "ok"}


@app.get(
    "/api/v1/parts",
    response_model=list[Part],
    tags=["parts"],
    dependencies=[Depends(api_key_header)],
)
def search_parts(
    q: str = Query("", description="Search by part name or code"),
    category: str | None = Query(None, description="Filter by category"),
) -> list[Part]:
    term = q.lower()
    results = [p for p in PARTS if term in p.name.lower() or term in p.code.lower()]
    if category:
        results = [p for p in results if p.category == category.lower()]
    return results


@app.get(
    "/api/v1/parts/{part_id}",
    response_model=Part,
    tags=["parts"],
    dependencies=[Depends(api_key_header)],
)
def get_part(part_id: int) -> Part:
    for part in PARTS:
        if part.id == part_id:
            return part
    raise HTTPException(status_code=404, detail="Part not found")
