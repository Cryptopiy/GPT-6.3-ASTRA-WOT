"""Build the three standalone Windows editions in a disposable copy. Python 3.10+."""
import argparse, json, os, re, shutil, subprocess, tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parent
def translate(path,lang):
    if lang=='ru':return
    table=json.loads((ROOT/'locales'/f'{path.name}.json').read_text('utf-8'))
    for p in path.rglob('*'):
        if p.suffix not in {'.cs','.html','.gd','.godot','.cfg'}:continue
        txt=p.read_text('utf-8')
        # Compass points and crew initials share letters in Russian.
        txt=txt.replace('["С","СВ","В","ЮВ","Ю","ЮЗ","З","СЗ"]','["N","NE","E","SE","S","SW","W","NW"]')
        def change(m):
            s=m[2];q=m[1]
            return q+table.get(s,s)+q
        txt=re.sub(r"""(['"\x60])((?:\\.|(?!\1)[^\n])*?)\1""",change,txt)
        if p.suffix=='.html':
            txt=txt.replace('lang="ru"','lang="en"').replace('<title>Гром за рекой</title>','<title>Thunder Ford</title>')
        p.write_text(txt,'utf-8')
def build(game,lang,out,gd):
    name={'10min':'RiverSprint','1h':'IronVale','24h':'ThunderFord'}[game]
    target=out/f'{name}-{lang.upper()}.exe'
    with tempfile.TemporaryDirectory(prefix='build-tanks-') as tmp:
        root=Path(tmp)/game
        shutil.copytree(ROOT/game/'src',root,ignore=shutil.ignore_patterns('References','.godot','bin','obj','__pycache__'))
        translate(root,lang)
        if game=='10min':
            shutil.copyfile(root/'Browser/index.html',out/f'{name}-{lang.upper()}.html')
            dest=Path(tmp)/'publish'
            subprocess.run(['dotnet','publish','RiverSprint.csproj','-c','Release','-o',dest],cwd=root/'Windows/src',check=True)
            shutil.copyfile(dest/'RiverSprint.exe',target)
        else:
            project=root/'ThunderFord' if game=='24h' else root
            for args in [['--editor','--import'],['--export-release','Windows Desktop',str(target)]]:
                subprocess.run([gd,'--headless','--path',project,*args],check=True)
            if not target.is_file() or target.with_suffix('.pck').exists():raise RuntimeError('Expected embedded game pack')
    print(target.name,target.stat().st_size,flush=True)
if __name__=='__main__':
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--godot',default='godot')
    ap.add_argument('--game',choices=['10min','1h','24h'],nargs='+',default=['10min','1h','24h'])
    ap.add_argument('--lang',choices=['ru','en'],nargs='+',default=['ru','en'])
    ap.add_argument('--out',type=Path,default=ROOT/'build')
    args=ap.parse_args()
    out=args.out.resolve();out.mkdir(parents=True,exist_ok=True)
    for lang in args.lang:
        for game in args.game: build(game,lang,out,args.godot)
