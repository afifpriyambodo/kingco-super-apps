'use strict';
{
/* Aplikasi yang sudah diinstal dulu dibuka dari alamat ini, jadi langsung teruskan ke kasir. */
if(matchMedia('(display-mode: standalone)').matches||navigator.standalone)location.replace('app.html');
const $=i=>document.getElementById(i),ID=()=>Identitas.kini;
const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const luar=(u,t)=>`<a href="${esc(u)}" target="_blank" rel="noopener">${t}</a>`,wa=n=>'https://wa.me/'+String(n).replace(/\D/g,'');

/* deretan toko: dinding, sisi teduh, tenda, dan papan nama dari data */
const W=[['#e07a5f','#c4624a','#fff4e0'],['#f0e2c4','#d8c6a0','#2f8f83'],['#e9b44c','#cf982f','#7a3b2e'],['#6fb1c9','#5396af','#fff4e0'],['#c9d6a3','#adbd82','#e07a5f']],T=[330,290,310,350,300];
const kios=({nama},i)=>{const[d,s,t]=W[i%W.length],h=T[i%T.length],y=400-h,f=Math.min(27,205/(nama.length*.58)),atap=i%3===0?`<path d="M20 ${y}h220v-16h-60l-50-26-50 26H20z" fill="${s}"/>`:i%3===1?`<path d="M12 ${y-12}h236v14H12z" fill="${s}"/>`:`<path d="M20 ${y}v-18h30v-12h30v12h100v-12h30v12h30v18z" fill="${s}"/>`;
return`<svg viewBox="8 0 244 400" width="244" height="400">${atap}<path d="M20 ${y}h220v${h}H20z" fill="${d}"/><path d="M204 ${y}h36v${h}h-36z" fill="${s}"/>
${[0,1,2].map(k=>`<path d="M${44+k*62} ${y+66}v-26a19 19 0 0138 0v26z" fill="${(k+i)%3?'#ffe3a0':'#31564a'}"/><path d="M${40+k*62} ${y+66}h46v6h-46z" fill="${s}"/>`).join('')}
<path d="M20 210h220v40H20z" fill="#123f33"/><text x="130" y="238" text-anchor="middle" font-size="${f}" fill="#fff">${esc(nama)}</text>
<path d="M36 290h112v82H36z" fill="#ffe3a0"/><path d="M36 372l60-82h30l-60 82z" fill="#fff3cf"/><path d="M36 346h112v6H36zM89 290h5v82h-5z" fill="${s}"/>
<path d="M166 290h52v110h-52z" fill="#123f33"/><path d="M173 298h38v58h-38z" fill="#ffe3a0"/><circle cx="210" cy="368" r="3" fill="#ffe3a0"/>
${[...Array(8)].map((_,k)=>{const x=16+k*28.5;return`<path d="M${x} 250h28.5v32a14.25 12 0 01-28.5 0z" fill="${k%2?'#fffaf0':t==='#fff4e0'?'#0f6b50':t}"/>`}).join('')}<path d="M16 250h228v7H16z" fill="#0002"/></svg>`};
const ANGKA=['','satu','dua','tiga','empat','lima','enam','tujuh','delapan','sembilan','sepuluh'],https=u=>/^https:\/\//.test(u||'');
function gambar(toko){const n=toko.map(t=>t.nama),a=n.length;
$('h1').textContent=ID().judul||(a===1?'Selamat datang di '+n[0]+'.':'Satu nama di balik '+(ANGKA[a]||a)+' toko.');
$('sub').textContent=ID().pembuka||ID().usaha+' mengelola '+(a<3?n.join(' dan '):n.slice(0,-1).join(', ')+', dan '+n[a-1])+'.';
$('jalan').innerHTML=toko.map(kios).join('');
$('daftar').innerHTML=toko.map((t,i)=>{const L=[t.wa&&luar(wa(t.wa),'WhatsApp'),https(t.peta)&&luar(t.peta,'Lihat peta')].filter(Boolean).join('');
const g=Identitas.logoToko(t.logo);return`<li>${g?`<img src="${esc(g)}" alt="">`:`<i style="background:${W[i%W.length][0]}"></i>`}<h3>${esc(t.nama)}</h3><div>${t.tentang?`<p>${esc(t.tentang)}</p>`:''}${t.alamat?`<p class="redup">${esc(t.alamat)}</p>`:''}${t.jam?`<p class="redup">Buka ${esc(t.jam)}</p>`:''}${L?`<p class="taut">${L}</p>`:''}</div></li>`}).join('');$('daftar').classList.toggle('berlogo',toko.some(t=>Identitas.logoToko(t.logo)))}
/* Toko yang dinyalakan pemilik di Pengaturan > Toko. Selama belum ada, atau server tidak terjangkau, pakai js/info.js. */
const ST='kingco.toko',S=window.KINGCO||{};let lama=null,L0;try{lama=JSON.parse(localStorage.getItem(ST))}catch{}
const lukis=L=>{L0=L?.length?L:window.INFO.toko;gambar(L0);Identitas.muatLogo(L0.map(t=>t.logo)).then(x=>x&&gambar(L0))};lukis(lama);
if(S.url&&S.key)fetch(S.url+'/rest/v1/rpc/toko_publik',{headers:{apikey:S.key}}).then(r=>r.ok?r.json():null).then(L=>{if(!Array.isArray(L)||JSON.stringify(L)===JSON.stringify(lama||[]))return;lukis(L);try{L.length?localStorage.setItem(ST,JSON.stringify(L)):localStorage.removeItem(ST)}catch{}}).catch(()=>{});
function kontak(){const b=window.INFO.kontak,d=ID(),kontak={wa:d.wa||b.wa,email:d.email||b.email,instagram:d.ig||b.instagram},K=[kontak.wa&&luar(wa(kontak.wa),'WhatsApp'),kontak.email&&`<a href="mailto:${esc(kontak.email)}">${esc(kontak.email)}</a>`,kontak.instagram&&luar('https://instagram.com/'+kontak.instagram,'@'+esc(kontak.instagram))].filter(Boolean);
$('kon').innerHTML=K.join('');$('kontak').hidden=$('nk').hidden=!K.length;document.querySelector('meta[name=description]').content='Daftar toko yang dikelola '+d.usaha+'.'}
Identitas.saat=()=>{gambar(L0);kontak()};kontak();Identitas.isi();Identitas.muat();
$('th').textContent=new Date().getFullYear();
try{if(localStorage.getItem('kingco.uid'))for(const a of document.querySelectorAll('[data-masuk]'))a.textContent='Buka aplikasi'}catch{}
}
