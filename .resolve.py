import re,sys,json
def resolve(path, choices):
    s=open(path,encoding='utf-8',newline='').read()
    pat=re.compile(r'<<<<<<< HEAD\r?\n(.*?)\|\|\|\|\|\|\| [^\n]*\n(.*?)=======\r?\n(.*?)>>>>>>> origin/main\r?\n',re.S)
    i=[0]
    def rep(m):
        c=choices[i[0]]; i[0]+=1
        o,b,t=m.group(1),m.group(2),m.group(3)
        if c=='ours': return o
        if c=='theirs': return t
        if c=='both': return o+t
        if c=='both-rev': return t+o
        return c
    s2=pat.sub(rep,s)
    assert i[0]==len(choices),(path,i[0])
    open(path,'w',encoding='utf-8',newline='').write(s2)
