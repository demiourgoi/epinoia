"""Lean hook entry points for the Vibe CLI (stdlib only, per D9).

The hooks parse the Vibe payload, make one localhost HTTP request, and
exit; they never import the uvicorn/Starlette stack — only the lazily
launched server does.
"""
