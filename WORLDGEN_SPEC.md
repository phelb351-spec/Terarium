# WORLDGEN_V2_SPEC — Regras Obrigatórias de Arquitetura (Godot 4)

## Objetivo
Implementar um gerador de mundo voxel modular inspirado na arquitetura oficial **Hytale WorldGen V2 (`HytaleGenerator`)**, com Cubic Chunks 3D, grafo de nós de densidade carregado de JSON, clima 5D + 4 zonas, cavernas em 3 camadas com aquíferos locais, heurísticas Scanner/Pattern e estruturas/dungeons por âncoras de região 8×8 chunks — otimizado para memória baixa e execução em threads no Android.

## Convenções Técnicas (NÃO violar)
1. **Engine:** Godot 4, GDScript estaticamente tipado em 100% das variáveis e funções.
2. **Tamanho do Chunk:** `16 × 16 × 16` voxels (`4.096`). Índice plano em bitshift: `x | (z << 4) | (y << 8)`.
3. **Memória do Chunk:** suportar 3 modos: `UNIFORM_EMPTY` (0 bytes de array), `UNIFORM_SOLID` (inteiro único) e `PALETTED` (`PackedByteArray` de 4096 + `palette: PackedInt32Array`). Não instanciar array de 4096 bytes para ar ou sólido uniforme.
4. **Determinismo:** PROIBIDO usar `randi()`, `randf()` ou estado global mutável na geração. Toda aleatoriedade vem de `WorldSeed.hash_int(seed, x, y, z, salt)`.
5. **Densidade 3D:** amostrar o grafo em grade `5 × 5 × 5` (`stride = 4`, apenas 125 avaliações/chunk) e fazer upsampling trilinear para `16 × 16 × 16`. Nunca avaliar grafo 3D completo 4096 vezes por chunk.
6. **Isolamento de Thread:** os estágios 0–4 e o mesher nunca acessam a SceneTree (`Node`, `get_tree()`, `get_node()`). Só o `ChunkManager` na main thread instancia/atualiza `MeshInstance3D` e `StaticBody3D` (orçamento por frame: máx. 2–4 chunks).
7. **Meshing:** PROIBIDO usar `SurfaceTool`. Preencher diretamente `PackedVector3Array` (verts/normals), `PackedFloat32Array` (tangents), `PackedVector2Array` (UVs em espaço de mundo módulo 2: `world * 0.5`), `PackedVector2Array` (`UV2.x` = layer index do `Texture2DArray`), `PackedColorArray` (AO + biome tint) e `PackedInt32Array` (indices), gerando via `ArrayMesh.add_surface_from_arrays()`. Separar passes `OPAQUE`, `CUTOUT` e `FLUID`. Não mesclar quads no Greedy Meshing se os 4 valores de AO ou o material diferirem.
8. **Materiais & Arte Hytale (32px/bloco, estilo ilustrado):** usar `Texture2DArray` com camadas `64 × 64` (padrão sem costura 2×2 blocos = exatos `32px/bloco`) para eliminar emendas/bleeding no Greedy Meshing e acabar com repetição visual de grade 1×1.
9. **Estruturas / Context Size:** nunca carregar chunks vizinhos recursivamente para colocar árvores ou dungeons. Usar `StructureAnchor` pré-planejado por região `8 × 8` chunks (`128 × 128` blocos) e recortar pela `AABB` do chunk atual.
10. **Sem monolitos:** respeitar rigorosamente a estrutura de pastas `res://worldgen_v2/{core,nodes,biomes,stages,structures,runtime,data}`.
