"""Check map ROM and demo routes. Optionally write input directions for the RTL test."""
from argparse import ArgumentParser
from collections import deque
from pathlib import Path
import json
import re

parser=ArgumentParser()
parser.add_argument("--routes",type=Path)
args=parser.parse_args()
root=Path(__file__).resolve().parent.parent
data=json.loads((root/"tools/levels.json").read_text())
rom={int(i):int(v,16) for i,v in re.findall(
    r"map_rom\[(\d+)\]=25'h([0-9a-f]+);",(root/"RTL/level_data.vh").read_text())}
assert len(rom)==95 and len(data["maps"])==5
directions=((0,-1,1),(0,1,2),(-1,0,4),(1,0,8))
route_lines=[]
for level,grid in enumerate(data["maps"]):
    assert all(((rom[level*19+y]>>x)&1)==grid[y][x]
               for y in range(19) for x in range(25))
    assert len(grid)==19 and all(len(row)==25 and row[0] and row[-1] for row in grid)
    assert all(grid[0]) and all(grid[-1])
    assert len(data["boxes"][level])==2
    assert len(data["exits"][level])==1
    assert len(data["monsters"][level])==(1 if level<3 else 2)
    start=(1,1)
    exit_tile=tuple(v//20 for v in data["exits"][level][0])
    prev={start:(None,None)}
    queue=deque([start])
    junctions=0
    while queue:
        x,y=queue.popleft()
        adjacent=0
        for dx,dy,mask in directions:
            nx,ny=x+dx,y+dy
            if 0<=nx<25 and 0<=ny<19 and not grid[ny][nx]:
                adjacent+=1
                if (nx,ny) not in prev:
                    prev[nx,ny]=((x,y),mask)
                    queue.append((nx,ny))
        junctions+=adjacent>=3
    assert len(prev)==sum(cell==0 for row in grid for cell in row)
    assert junctions>=2,(level+1,"junction count")
    route=[]
    cells={exit_tile}
    point=exit_tile
    while point!=start:
        point,mask=prev[point]
        cells.add(point)
        route.append(mask)
    assert 32<=len(route)<=46,(level+1,"route length",len(route))
    for group,min_gap in (("boxes",1),("monsters",3)):
        for px,py in data[group][level]:
            tile=(px//20,py//20)
            assert tile in prev,(level+1,group,tile)
            distance=min(abs(tile[0]-x)+abs(tile[1]-y) for x,y in cells)
            assert distance>=min_gap,(level+1,group,tile,"too close to route")
    route_lines.append(" ".join(map(str,[len(route),*reversed(route)])))
    print(f"Level {level+1}: {len(route)} tiles, {junctions} junctions, {len(route)*0.32:.1f} s walking")
if args.routes:
    args.routes.write_text("\n".join(route_lines)+"\n",encoding="ascii")
print("PASS levels: five 25x19 ROMs, connected paths and optional branches")
