import React, {useState} from 'react'
import {Heart, ChevronRight, CalendarCheck, Sparkles, Mail} from 'lucide-react'
import {Action} from './Action'
import {GlassInput} from './components/liquid-glass/glass-input'
import {GlassTabs} from './components/liquid-glass/glass-tabs'

export function Avatar({person}) {
  return person.avatar
    ? <img className="avatar" alt="" src={'data:image/png;base64,'+person.avatar}/>
    : <span className="avatar" aria-hidden="true">{Array.from(person.name)[0]}</span>
}

function Person({person, detail}) {
  return <span className="person">
    <Avatar person={person}/>
    <span className="identity-name"><strong>{person.name}</strong><small>{detail ?? (person.status && <>
      <span className={person.online?'online':'offline'}/>{person.status}
    </>)}</small></span>
  </span>
}

export function Home({page, text, send}) {
  const {pending,upcoming,wishes}=page.counts
  return <div className="home-view">
    <div className="couple">
      {page.people.map((person,i)=><React.Fragment key={i}>
        {i===1 && <Heart className="love" size={25} fill="currentColor" aria-hidden="true"/>}
        <Person person={person}/>
      </React.Fragment>)}
    </div>
    {page.state && <small className="home-state"><span className={page.online?'online':'offline'}/>{page.state}</small>}
    {page.unread && <Action id="gift.unread" onClick={()=>send('gifts')}><Mail size={18}/>{page.unread}</Action>}
    <div className="metrics">
      {pending!=null && <section>
        <button id="home.pending" onClick={()=>send('pending')}>
          <CalendarCheck aria-hidden="true"/><strong>{text['plans.filter.pending']}</strong>
          <b>{pending}</b><ChevronRight aria-hidden="true"/>
        </button>
        {upcoming>0 && <small className="upcoming">{text['nav.upcoming']} · {upcoming}</small>}
        {page.upcoming.map(task=><button className="next-task" key={task.id} id={'home.task.open.'+task.id} onClick={()=>send('task',task.id)}>
          <span>{task.title}</span><small>{task.date?.replace('T',' ')}</small>
        </button>)}
      </section>}
      {(wishes!=null||page.recent) && <section>
        <button id="home.wishes" onClick={()=>send('wishes')}>
          <Sparkles aria-hidden="true"/><strong>{text['copy.status.cad05cf5be73']}</strong>
          <b>{wishes}</b><ChevronRight aria-hidden="true"/>
        </button>
        {page.recent && <>
          <small>{text['copy.status.a7363b44d657']} · {page.recent.date}</small>
          <div className="latest"><span>{page.recent.title}</span><b>{page.recent.amount}</b></div>
        </>}
      </section>}
    </div>
    {page.warning && <aside role="alert">{page.warning}</aside>}
  </div>
}

export function Settings({page, text, send}) {
  const [own] = page.people
  const [name,setName] = useState(own.name)
  const [role,setRole] = useState(own.role)
  const draft=(name,role)=>{if(page.profileOnly)send('profileDraft',name,{role})}
  const title = text['copy.guidance.7a1e2b964b67']
  const form=<div className="preferences">
    <div className="person">
      {!page.appearance && <Avatar person={own}/>}
      <Action disabled={page.importing} onClick={()=>send('avatar')}>{text['copy.action.b49918dc7f72']}</Action>
      {page.canRemove && <Action disabled={page.importing} onClick={()=>send('remove')}>{text['copy.action.a91feb645e62']}</Action>}
      {page.importing && <progress/>}
    </div>
    <GlassInput id="settings.displayName" size="lg" placeholder={title} aria-label={title} value={name} onValueChange={value=>{setName(value);draft(value,role)}} clearable={false}/>
    <div className="segments">
      <GlassTabs highlightClassName="selection" aria-label={text['copy.guidance.3ae0703dd5cd']} value={role} onValueChange={value=>{setRole(value);draft(name,value)}} size="lg"
        options={(page.initial?['boyfriend','girlfriend']:['boyfriend','girlfriend','unknown']).map(value=>({value,label:text['role.'+value]}))}/>
    </div>
    {own.role==='unknown' && <small>{text['copy.guidance.af004a022055']}</small>}
    {page.guidance && <small>{page.guidance}</small>}
    <Action id="settings.saveProfile" disabled={!name.trim()||page.importing||page.readOnly} primary
      onClick={()=>send('save',name,{role})}>{text['copy.action.c0a70fcb56f0']}</Action>
    {page.profileOnly && !page.initial && <Action id="sheet.cancel" onClick={()=>send('cancel')}>{text['copy.action.2cd0f3be8738']}</Action>}
  </div>
  if(!page.appearance)return form
  const partner=page.people[1]
  return <div className="preferences account">
    <details className="fold">
      <summary id="profile.open">
        <Person person={own} detail={text['role.'+own.role]}/>
        <span>{text['copy.status.0657ef66163c']}</span>
      </summary>
      {form}
    </details>
    {partner && <Person person={partner} detail={text['role.'+partner.role]}/>}
    <strong>{text['copy.status.3a7f9c11d059']}</strong>
    <div className="segments" id="settings.appearance">
      <GlassTabs highlightClassName="selection" aria-label={text['copy.guidance.86a63f23a076']} value={page.appearance} onValueChange={v=>send('appearance',v)} size="lg"
        options={['system','light','dark'].map((value,i)=>({value,label:text['copy.guidance.'+['217cfe7db1e3','dbcd5e7bb7a0','60acc53f13a5'][i]]}))}/>
    </div>
    <small className="version">{page.version}</small>
  </div>
}

export function Identity({fields}) {
  return <div className="identity">{fields.map(f=><div key={f.label}>
    <small>{f.label}</small><code>{f.value}</code>
  </div>)}</div>
}

export function Account({page,send,text}){
  const [own,...others]=page.people
  return <div className="preferences account">
    <button className="profile-link" id="profile.open" disabled={page.readOnly} onClick={()=>send('profile')}>
      {own && <Person person={own} detail={text['role.'+own.role]}/>}
      <span>{page.profile}</span><ChevronRight size={18} aria-hidden="true"/>
    </button>
    {others.map((person,i)=><Person key={i} person={person} detail={text['role.'+person.role]}/>)}
    <details className="fold">
      <summary>{page.deviceName}</summary>
      <Identity fields={page.identity}/>
      {page.guidance && <small>{page.guidance}</small>}
    </details>
    <small className="version">{page.version}</small>
  </div>
}
