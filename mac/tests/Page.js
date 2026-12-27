const outcome={}
const check=(name,value)=>outcome[name]=!!value
check('heading literal hash',md('# C#').textContent==='C#')
check('code fence with info is content',md('~~~js\na\n~~~js\nb\n~~~~').querySelector('pre').textContent.includes('b'))
check('HTML inert',!md('<img src=x onerror=alert(1)>').querySelector('img'))
check('unsafe links',!md('[click](javascript:alert)').querySelector('a'))
check('bold text',md('**example**').querySelector('strong')?.textContent==='example')
refreshPrefSections()
check('section defaults',!$('#pref-body-general').inert&&!$('#pref-body-appearance').inert&&$('#pref-body-models').inert)
$('#pref-toggle-models').click()
setPrefSection('models',false)
refreshPrefSections()
check('saved disclosure',!$('#pref-body-models').inert)
await chooseWindowSize()
check('old native blocked',!fake.calls.some(m=>m.action==='sizePicker')&&!$('#sizeUnavailableSettings').hidden)
fake.prefs={sizePickerVersion:version}
await chooseWindowSize()
check('picker handshake',fake.calls.some(m=>m.action==='sizePicker'&&m.text===command))
showSizeState('empty')
check('empty preview',$('#sizeAnswer').hidden)
showSizeState('response')
sizePickerReadout()
check('response readout',!$('#sizeAnswer').hidden&&$('#sizeReadout').textContent==='480 × 360 pt')
fake.prefs={bindings,glassActive:.35,glassInactive:.25,glassMin:.1,glassMax:.92,dreaming:true}
await warm()
fake.prefs={...fake.prefs,glassActive:.72,dreaming:false,defaultModel:fake.choice}
fake.choice='study'
fake.prefs.defaultModel=fake.choice
await summon({mode:'selection'})
check('warm pane adopts changed default',model.value==='study')
check('fresh appearance on summon',$('#glassActiveOut').textContent==='72%')
applyPreferences(fake.prefs)
check('existing pane opacity',$('#glassActiveOut').textContent==='72%'&&$('#glassInactiveOut').textContent==='25%')
check('disabled dream button',$('#dreamNow').disabled)
model.value=''
await models()
check('active selection preserved',model.value==='')
let discovered
fake.discovery=new Promise(resolve=>discovered=resolve)
fake.prefs.defaultModel='study'
await summon({mode:'selection'})
check('default before discovery completes',model.value==='study')
model.value=''
model.dispatchEvent(new Event('change'))
discovered({ollama:['study'],cloud:[],default:'study'})
await new Promise(resolve=>setTimeout(resolve,0))
check('discovery respects manual choice',model.value==='')
fake.discovery=null
let release
fake.ask=()=>new Promise(resolve=>release=resolve)
const job={question:'draft',choice:'',turnScope:'selection'}
queue.push(job)
const running=respond()
streamUpdate('stale','wrong')
check('ignore stale stream',!streamText)
streamUpdate(streamID,'partial')
check('partial answer',pending.textContent.includes('partial'))
pending.querySelector('button').click()
streamUpdate(streamID,'late')
check('stop dispatched',fake.calls.some(m=>m.action==='stop'&&m.text===streamID)&&streamText==='partial')
release('late')
await running
check('stop keeps draft',!current&&!busy&&input.value==='draft'&&!queue.length)
input.value=''
fake.ask=()=>{throw new Error('model|Missing credential')}
queue.push(job,{...job,question:'queued'})
await respond()
check('failed question returns, the rest wait',input.value==='draft'&&held.length===1&&held[0].question==='queued'&&waiting.textContent.includes('queued')&&!queue.length&&!busy)
check('model error shown',$('#notice').textContent.includes('Missing credential'))
check('timeout classified',describe(timeoutError()).kind==='timeout')

// Answers: formulas, tables, lists, stars, reasoning, direction.
const html=text=>md(text).innerHTML
check('stars in code and sums stay',md('Use 2*3*4 and a**b**c and __init__ here').textContent==='Use 2*3*4 and a**b**c and __init__ here'&&!md('2*3*4 and __init__').querySelector('em,strong'))
check('emphasis still works',md('*one* _two_ __three words__ **four**').querySelectorAll('em,strong').length===4)
check('prices are not formulas',!md('It costs $5 to $10, or $7.').querySelector('.math,.tex'))
check('formulas drawn',!!window.katex&&md('So $\\frac{a}{b}$ and \\(x^2\\).').querySelectorAll('math').length===2)
check('display formula',!!md('Area:\n$$\nA=\\pi r^2\n$$\nDone').querySelector('.display math'))
check('broken formula stays readable',md('$\\frac{a$').textContent.includes('\\frac{a'))
const grid=md('| Name | Size |\n|:--|--:|\n| a\\|b | 1 |\n| `x|y` | 2 |').querySelector('table')
check('table',grid?.rows.length===3&&grid.rows[1].cells[0].textContent==='a|b'&&grid.rows[2].cells[0].textContent==='x|y'&&grid.rows[1].cells[1].style.textAlign==='right')
check('pipe in a sentence is not a table',!md('a | b\nnext line').querySelector('table'))
check('nested list',md('1. One\n   - inner\n   - more\n2. Two').querySelectorAll('ol>li').length===2&&!!md('1. One\n   - inner').querySelector('ol>li>ul>li'))
check('list survives blank lines',md('1. One\n\n2. Two\n\n3. Three').querySelectorAll('ol').length===1)
check('reasoning hidden',spoken('<think>hmm</think>\n\nYes')==='Yes'&&spoken('<think>still going')==='')
check('right to left',md('هذا نص عربي').dir==='rtl'&&md('Plain').dir!=='rtl')

// The passage survives a long thread, whatever the model.
current={id:'long',items:[{id:1,question:'First question?',quote:'THE PASSAGE '+'p'.repeat(900),answer:'a'.repeat(1500),replies:Array.from({length:12},(_,i)=>({question:'Q'+i,answer:'b'.repeat(700)}))}]}
const chain=buildChain(current.items[0],LIMITS.device.prior)
check('long thread keeps the passage and the latest turn',chain.length<=LIMITS.device.prior+5&&chain.includes('THE PASSAGE')&&chain.includes('First question?')&&chain.endsWith('b'))
check('prompt fits the model',size(composePrompt({screen:'s'.repeat(30000),prior:chain,quoted:'q'.repeat(12000),question:'Why?',choice:''}))<LIMITS.device.total+200)
check('Chinese text counts for more',size(composePrompt({screen:'',prior:'',quoted:'水'.repeat(12000),question:'Why?',choice:''}))<LIMITS.device.total+200)
check('passage found across line breaks',locate('x'.repeat(500)+'The quick\nbrown  fox','The quick brown fox')===500)

// Two windows on one note.
const mine={id:'n',revision:1,items:[{id:1,question:'A',answer:'a'},{id:2,parent:1,question:'Mine',answer:'m'},{id:3,parent:2,question:'Mine too',answer:'m'}]}
const disk={id:'n',revision:2,items:[{id:1,question:'A',answer:'a',replies:[{question:'R',answer:'r',at:1}]},{id:2,parent:1,question:'Theirs',answer:'t'}]}
fake.save=text=>{const n=JSON.parse(text);if((n.revision||0)!==disk.revision)throw new Error('conflict|'+JSON.stringify(disk));fake.stored=n;return true}
current=mine
await save(mine)
const both=fake.stored?.items||[]
check('two windows merge',both.length===4&&both.some(i=>i.question==='Theirs')&&both.some(i=>i.question==='Mine')&&both[0].replies?.length===1&&new Set(both.map(i=>i.id)).size===4)
check('merged branches keep their parent',both.find(i=>i.question==='Mine too').parent===both.find(i=>i.question==='Mine').id)
fake.save=text=>{const n=JSON.parse(text);if(n.id==='gone')throw new Error('deleted|');fake.stored=n;return true}
const gone={id:'gone',revision:3,items:[{id:1,question:'A',answer:'a'}]}
await save(gone)
check('deleted note saved as new',fake.stored.id!=='gone'&&fake.stored.items.length===1)
fake.save=null

// Retry keeps the earlier answer. A cut answer can continue.
held.length=0
const item={id:1,question:'A',answer:'old'}
current={id:'v',items:[item]}
fake.ask=()=>({text:'new but',cut:true})
await retryAnswer(item)
check('retry keeps versions',item.answer==='new but'&&item.versions.length===2&&item.versions[0].answer==='old'&&main.textContent.includes('2 / 2'))
check('cut answer marked',item.cut&&!!main.querySelector('.cutoff'))
fake.ask=()=>'finished.'
await retryAnswer(item,undefined,undefined,true)
check('continue appends',item.answer==='new but finished.'&&!item.cut)
showVersion(item,0)
check('older version returns',item.answer==='old')

// No text goes to a cloud model without a yes.
fake.discovery=Promise.resolve({ollama:[],cloud:[{id:'c1',name:'Cloudy',provider:'openai',model:'x'}],default:'',apple:true})
await models()
model.value=''
let sentTo
failure(new Error('model|Nope'),choice=>sentTo=choice)
const swap=[...$('#notice').querySelectorAll('button')].at(-1)
check('switch names the model',swap.textContent==='Switch to Cloudy')
await swap.onclick()
check('cloud needs a yes',sentTo===undefined&&$('#notice').textContent.includes('leave this Mac'))
$('#notice').querySelector('button').click()
check('cloud after a yes',sentTo==='cloud:c1')
fake.discovery=null
model.value=''

// Unsent questions and limits.
reset()
input.value='my unsent question'
$('#hide').click()
check('draft kept on close',JSON.parse(localStorage.getItem('marginDraft')||'{}').text==='my unsent question'&&!input.value)
reset()
check('draft offered',!draftChip.hidden)
$('#draftUse').click()
check('draft restored',input.value==='my unsent question'&&!localStorage.getItem('marginDraft'))
input.value='x'.repeat(7000)
const before=queue.length
form.requestSubmit()
check('too long is not sent or trimmed',queue.length===before&&!busy&&input.value.length===7000&&$('#count').textContent.includes('Too long'))
input.value=''
grow()

// Setup can test the model, and never traps anyone.
onboardList={default:'',cloud:[]};onboardModels=['study'];onboardPrefs={appleModel:false}
onboardStep=3;drawOnboarding()
fake.ask=m=>m.model==='study'?'Air scatters blue light.':''
await $('#onboardTest').onclick()
check('setup test question',$('#onboardStatus').textContent==='It works: Air scatters blue light.')
onboardModels=[];drawOnboarding()
check('setup says when there is no model',$('#onboardTest').hidden&&$('#onboardNext').textContent==='Continue without a model')
onboardStep=4;drawOnboarding()
check('window size step can be skipped',!$('#onboardNext').hidden)

// Shortcuts follow the letter on the key.
layoutKeys={KeyQ:'A'}
check('typed letter wins',keyName({key:'a',code:'KeyQ',altKey:false})==='A')
check('layout decides with Option',keyName({key:'æ',code:'KeyQ',altKey:true})==='A')
check('US place as a last resort',keyName({key:'ь',code:'KeyM',altKey:false})==='M')

// History draws in batches; search says how much it found.
notes=Array.from({length:200},(_,i)=>({id:'h'+i,app:'App',items:[{id:1,question:'Question '+i,answer:'x'}]}))
historyOpen=true;historyCards()
check('history in batches',main.querySelectorAll('.entry').length===PAGE)
moreCards()
check('history continues',main.querySelectorAll('.entry').length===PAGE*2)
historyOpen=false
const found=()=>results.querySelectorAll('button:not(.moreResults)').length
query.value='question'
filterPopup()
check('search counts',$('#resultCount').textContent==='Showing 60 of 200'&&found()===60)
results.querySelector('.moreResults').click()
check('search shows more',found()===120)
return outcome
