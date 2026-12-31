"""Exercise upstream handlers from a trusted checkout with in-memory dependencies."""
import ast
from contextlib import nullcontext
from datetime import date
import json
from pathlib import Path
import sys
from types import SimpleNamespace as NS

app = Path(sys.argv[1]) / "app"
activities = json.loads(Path(__file__).with_name("piefed-votes.json").read_text())
like, undo = activities[0], activities[1]
assert undo["object"] == like
noop = lambda *a, **kw: None
redis = NS(lock=lambda *a, **kw: nullcontext(), set=noop)
sys.modules['app'] = NS(redis_client=redis)
sys.modules['app.utils'] = NS(blocked_users=noop, blocked_instances=noop,
                              wilson_confidence_lower_bound=lambda *a: 1)
votes = {}
class Vote(NS):
    def __init__(self, **kw):
        super().__init__(id=1, **kw)
    @classmethod
    def filter_by(cls, **kw):
        return NS(first=lambda: votes.get(kw['user_id']))
Vote.query = PostVote = PostReplyVote = Vote
db = NS(session=NS(commit=noop, query=lambda *a: Vote, execute=noop,
                    delete=lambda v:votes.pop(v.user_id), add=lambda v:votes.update({v.user_id:v})))
text = lambda s:s
votes_cast_today = lambda _:0
can_upvote = lambda *_:True
find_liked_object = lambda uri: obj if uri == like['object'] else None
instance_banned = lambda _:False
blocked_users = lambda _:set()
current_app = NS(config={'VOTE_QUOTA':100})
log_incoming_ap = announce_activity_to_followers = noop
APLOG_LIKE = APLOG_SUCCESS = 'ok'
class Post(NS): pass
class PostReply(NS): pass

def load(path, name, cls=None):
    tree=ast.parse((app/path).read_text())
    if cls:
        tree=next(n for n in tree.body if getattr(n,'name',None)==cls.__name__)
    fn=next(n for n in tree.body if getattr(n,'name',None)==name)
    for arg in fn.args.args:
        arg.annotation=None
    exec(compile(ast.Module([fn],type_ignores=[]),path,'exec'),globals())
    if cls:
        setattr(cls,name,globals()[name])

load('activitypub/routes.py','process_upvote')
load('activitypub/util.py','undo_vote')
for cls in (Post, PostReply):
    load('models.py','vote',cls)
    for initial in (True,False):
        user=NS(id=like['actor'], is_local=lambda:False, instance=NS(domain='test'))
        author=user if initial else NS(id='other')
        obj=cls(id=1,up_votes=1,down_votes=0,score=1,user_id=author.id,author=author,
                community=NS(low_quality=False,scale_by=lambda:0),reply_count=0,
                spicy_score=lambda:1,posted_at=None,post_ranking=lambda *_:1)
        votes={author.id:Vote(user_id=author.id,effect=1)}
        counts=[obj.up_votes]
        for _ in range(2):
            process_upvote(user,False,like,False)
            counts.append(obj.up_votes)
        for _ in range(2):
            undo_vote(None,None,undo['object']['object'],user)
            counts.append(obj.up_votes)
        print(cls.__name__, 'author' if initial else 'reader', counts)
        assert counts==([1,1,1,0,0] if initial else [1,2,2,1,1])
        obj.vote(user,'upvote',None)
        obj.vote(user,'upvote',None)
        assert obj.up_votes==counts[-1]
