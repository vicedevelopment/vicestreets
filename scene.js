const canvas=document.querySelector('canvas'), g=canvas.getContext('2d')
function box(x,y,w,h,c){g.fillStyle=c;g.fillRect(Math.round(x),Math.round(y),w,h)}
function label(s,x,y,size,c){g.fillStyle=c;g.textAlign='center';g.font='bold '+size+'px monospace';g.fillText(s,x,y)}
function palm(x,y,k){
 g.save();g.translate(x,y);g.scale(k,k)
 for(let i=0;i<38;i++)box(i*i*.017,i*5,9,6,i%3?'#241935':'#472441')
 for(let j=0;j<9;j++)for(let i=0;i<34;i++){
 let a=j*2.4
 box(i*2*Math.cos(a),i*Math.sin(a)*1.5+i*i*.044,6,5+Math.floor(10*Math.sin(i/11)),j%3?'#211934':'#382044')
 }
 g.restore()
}
function person(x,color,t,walk,reach,flip){
 g.save();g.translate(Math.round(x),242);g.scale(flip?-1:1,1)
 box(-17,-2,35,4,'#20153188')
 for(let i of [-1,1]){
 let dx=walk?Math.round(Math.sin(t/85)*5*i):0
 box(i*5-4,-23,8,16,'#241830');box(i*5-4+dx,-11,8,10,'#241830');box(i*5-4+dx,-4,11,4,'#ffe8d5')}
 g.translate(0,Math.round(Math.sin(t/350)))
 box(-10,-44,20,23,color);box(-10,-25,20,4,'#15152c');box(-7,-59,15,16,'#bd6853');box(5,-54,4,7,'#ffb078')
 box(-9,-61,16,9,'#22152f');box(-8,-55,6,8,'#22152f');box(-8,-62,16,5,color);box(3,-58,10,3,color)
 box(-12,-42,7,17,'#46244a');box(-11,-40,5,12,color)
 box(6,-41,6,reach?9:15,color);box(7,-33,reach?15:5,reach?5:11,'#ffad82')
 g.restore()
}
function paint(x,index,name,t,walk,npc,reach,locked){
 const w=canvas.width, mid=w/2, shift=index*640+320-x
 g.setTransform(1,0,0,1,0,0)
 const sky=g.createLinearGradient(0,0,0,175)
 ;['#674992','#ee6591','#ff9669','#ffe290'].forEach((c,i)=>sky.addColorStop(i/3,c))
 box(0,0,w,320,sky)
 for(let i=-47;i<=47;i++){let r=Math.sqrt(47**2-i*i);if(i<0||i%7>1)box(mid-r+shift*.1,87+i,2*r,1,'#fff2ab')}
 let rand=seeded(91+index)
 for(let j=0;j<2;j++)for(let i=-30;i<30;i++){
 let a=mid+i*22+shift*(.16+j*.15),h=70+Math.floor(rand()*65)+j*27
 box(a,h,24,185-h,j?'#54335e':'#965074')
 for(let row=h+5;row<175;row+=8)for(let col=3;col<21;col+=6)if(rand()<.32)box(a+col,row,3,3,'#ffbb86')
 }
 box(0,166,w,34,'#ac5984')
 for(let i=0;i<130;i++)box(rand()*w,167+rand()*29,rand()*25,2,'#ffae8588')
 box(0,190,w,4,'#332442')
 for(let i=-30;i<30;i++)box(mid+i*30+shift*.6,190,3,18,'#332442')
 box(0,204,w,47,'#976282');box(0,251,w,69,'#27223d');box(0,251,w,6,'#593956')
 g.save();g.translate(Math.round(mid+shift),0)
 for(let i=-15;i<=15;i++){box(i*60,205,2,45,'#744d72');box(i*60,296,35,3,'#94627b')}
 box(-120,206,240,43,locked?'#fb436f55':'#45ffcd44')
 box(-120,247,240,3,locked?'#ff799d':'#76ffdf')
 palm(102,65,.82);palm(-122,36,1);palm(259,27,1.02)
 box(-360,101,220,117,'#3a2347');box(-360,92,227,14,'#ee7089');box(-360,96,227,4,'#ffdda1')
 for(let i=-345;i<-150;i+=44){box(i,151,38,56,'#b24876');box(i,155,35,42,'#ff9c72');box(i,169,35,5,'#733354')}
 box(-360,141,228,4,'#65ffdb');label('NOVA  DINER',-230,132,24,'#ff96bc')
 box(150,206,158,26,'#2d1641');box(180,187,84,21,'#341e47');box(185,190,73,16,'#93507b');box(217,189,5,19,'#321d42')
 box(150,208,158,13,'#e14674');box(150,208,158,4,'#ff9e94');box(151,213,18,5,'#fff1bb')
 for(let i of [182,274]){box(i-12,218,24,22,'#19132b');box(i-7,222,14,13,'#786280')}
 box(-12,151,24,4,'#271932');box(-82,112,164,31,'#241936');box(-80,114,160,27,'#5dfad2');box(-78,116,156,23,'#263047')
 label(name.toUpperCase(),0,133,16,'#f2ffe6')
 g.restore()
 person(mid,'#65ffda',t,walk,reach,false)
 person(mid+npc,'#ff6690',t+100,false,reach,true)
}
