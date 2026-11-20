import sys, types, os, asyncio, json
os.environ.update(SUPABASE_URL="http://x", SUPABASE_SERVICE_ROLE_KEY="k", GROQ_API_KEY="g")
for n in ("edge_tts","dotenv","supabase"): sys.modules[n]=types.ModuleType(n)
sys.modules["dotenv"].load_dotenv=lambda *a,**k:None
DB={"words":[],"activity_words":[],"word_generation_log":[],"activity_word_options":[]}
class Q:
    def __init__(s,t): s.t=t; s.op="select"; s.f=[]; s.data=None; s.cnt=False
    def select(s,*a,**k): s.op="select"; s.cnt=k.get("count")=="exact"; return s
    def insert(s,d): s.op="insert"; s.data=d; return s
    def update(s,d): s.op="update"; s.data=d; return s
    def delete(s): s.op="delete"; return s
    def eq(s,k,v): s.f.append(("eq",k,v)); return s
    def in_(s,k,v): s.f.append(("in",k,v)); return s
    def limit(s,*a): return s
    def range(s,a,b): s.rng=(a,b); return s
    def order(s,*a,**k): return s
    def execute(s):
        rows=DB.setdefault(s.t,[])
        def m(r):
            for op,k,v in s.f:
                if op=="eq" and r.get(k)!=v: return False
                if op=="in" and r.get(k) not in v: return False
            return True
        if s.op=="insert":
            L=s.data if isinstance(s.data,list) else [s.data]; out=[]
            for d in L:
                d=dict(d); d.setdefault("id",f"{s.t}-{len(rows)+1}"); rows.append(d); out.append(d)
            return types.SimpleNamespace(data=out,count=len(out))
        if s.op=="update":
            for r in rows:
                if m(r): r.update(s.data)
            return types.SimpleNamespace(data=[],count=0)
        if s.op=="delete":
            DB[s.t]=[r for r in rows if not m(r)]; return types.SimpleNamespace(data=[],count=0)
        sel=[dict(r) for r in rows if m(r)]
        if s.t=="activity_words":
            for r in sel: r["words"]=next(({"word_text":w["word_text"]} for w in DB["words"] if w["id"]==r["word_id"]),None)
        return types.SimpleNamespace(data=sel,count=len(sel))
class Bucket:
    def upload(s,*a,**k): pass
    def get_public_url(s,p): return "http://u/"+p
class SB:
    def table(s,t): return Q(t)
    storage=types.SimpleNamespace(from_=lambda b: Bucket())
sys.modules["supabase"].create_client=lambda *a,**k: SB()
g=types.ModuleType("groq")
LLM={"items":[]}
class _C:
    def create(self,**k): return types.SimpleNamespace(choices=[types.SimpleNamespace(message=types.SimpleNamespace(content=json.dumps({"items":LLM["items"]})),finish_reason="stop")])
class Groq:
    def __init__(s,**k): s.chat=types.SimpleNamespace(completions=_C())
g.Groq=Groq
for c in ("BadRequestError","RateLimitError","APIConnectionError","APITimeoutError"): setattr(g,c,type(c,(Exception,),{}))
sys.modules["groq"]=g
sys.path.insert(0,"new/ran_api")
import services.generation_pipeline as gp
async def fake_audio(t): return b"mp3"
gp.generate_audio_bytes=fake_audio
gp._authoritative_skill_for_activity=lambda a:"skill_x"
import services.content_generation as cg
cg.generate_audio_bytes=fake_audio; cg._authoritative_skill_for_activity=lambda a:"skill_x"

def run(code,level,items,pre=None):
    for k in DB: DB[k]=[]
    if pre: pre()
    LLM["items"]=items
    r=asyncio.run(cg.run_generic_pipeline(activity_id="A",code=code,level=level,batch_size=5))
    return r

print("--- rhyme_match L1 (bad: dog!=rhyme_at)")
print(run("rhyme_match",1,[{"word":"cat","family":"rhyme_at"},{"word":"dog","family":"rhyme_at"},{"word":"hat","family":"rhyme_at"}]))
print([ (w["word_text"],) for w in DB["words"]], [l["payload"] for l in DB["word_generation_log"]])

print("--- rhyme reuse of existing approved word")
def pre(): DB["words"].append({"id":"w-old","word_text":"bat","status":"approved","content_type":"word"})
print(run("rhyme_match",1,[{"word":"bat","family":"rhyme_at"},{"word":"mat","family":"rhyme_at"}],pre))
print("linked:",[(a["word_id"],a["content_key"]) for a in DB["activity_words"]], "drafts:",[w["word_text"] for w in DB["words"] if w["status"]=="draft"])

print("--- pattern L2")
print(run("pattern_detective",2,[{"word":"ship","chunk":"sh"},{"word":"cat","chunk":"sh"},{"word":"boot","chunk":"oo"}]))
print([l["payload"].get("content_key") for l in DB["word_generation_log"]])

print("--- word_vines")
print(run("word_vines",1,[{"word":"dog","category":"animals","emoji":"🐶"},{"word":"cat","category":"animals","emoji":"cat"}]))
print([(w["word_text"],w.get("image_url")) for w in DB["words"]])

print("--- fill_the_blank")
print(run("fill_the_blank",1,[{"sentence":"The cat sat on the mat.","blank_word":"mat","options":["mat","hat","sun"],"skill":"cloze_context"},
                              {"sentence":"I like red apples.","blank_word":"green","options":["a","b"],"skill":"x"}]))
print([(w["word_text"],w["content_type"],w["status"],w.get("blank_word_id")) for w in DB["words"]])
print(DB["word_generation_log"][0]["payload"])

# approval path
import services.generation_pipeline as gp2
log=DB["word_generation_log"][0]; wid=log["word_id"]; log["status"]="draft"
gp.approve_word(wid)
print("approved ->",[(a["word_id"],a["skill_tag"],a["level_number"]) for a in DB["activity_words"]])
print("options:",[(o["option_text"],o["is_correct"]) for o in DB["activity_word_options"]])
print("word statuses:",[(w["word_text"],w["status"]) for w in DB["words"]])
print("--- sight words L1")
print(run("sight_word_flash",1,[{"word":"said"},{"word":"the"},{"word":"OK!"}]))
