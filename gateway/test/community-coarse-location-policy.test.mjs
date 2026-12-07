import test from "node:test";
import assert from "node:assert/strict";
import { CommunityCoordinator } from "../src/community-coordinator.mjs";
import { communityPolicy } from "../src/community-domain.mjs";
import { recordIdentity } from "../src/public-record-schema.mjs";

// Model only the provider/registry. Both final read filters are the actual production coordinator.
test("production coordinator excludes coarse-index candidates beyond3km from both map and chat",async()=>{
 const now=1800000000000,viewer="91000000-0000-4000-8000-000000000001",center={latitude:0,longitude:0};
 const items=[];
 for(const kind of ["presence","message"])for(const [i,meters]of [2999,3001,3400,3596].entries()){
  const accountID="91000000-0000-4000-8000-"+String(i+10).padStart(12,"0");
  const context={...recordIdentity(accountID,kind,kind==="presence"?"singleton":"91000000-0000-4000-8000-000000000020"),createdAt:now-1000,startedAt:now-1000};
  items.push({context,input:{active:1,name:"Synthetic boundary "+meters,text:"Synthetic boundary "+meters,song:"",songID:"",latitude:meters/6371000*180/Math.PI,longitude:0},record:{fields:{expiresAt:{value:now+600000}}}});
 }
 const lease={accountID:viewer,current:()=>true,candidates:async({kind})=>({records:new Map(items.filter(v=>v.context.kind===kind).map(v=>[v.context.recordName,true])),marker:null}),lookup:async(names,kind)=>items.filter(v=>v.context.kind===kind&&names.includes(v.context.recordName))};
 const coordinator=new CommunityCoordinator({state:{begin(){},assertActive(){},visible:()=>true,async admitRead(){}},authentication:{authorize:()=>({accountID:viewer})},repository:{beginRead:async()=>lease},cursorSecret:Buffer.alloc(32,7).toString("base64url"),clock:()=>now});
 assert.equal(communityPolicy.radius,3000);
 const map=(await coordinator.prepare("nearby",{coordinate:center},{accessToken:"synthetic"}))();
 assert.equal(map.users.length,1);assert.equal(map.users[0].name,"Synthetic boundary 2999");
 const chat=(await coordinator.prepare("messages",{coordinate:center},{accessToken:"synthetic"}))();
 assert.equal(chat.messages.length,1);assert.equal(chat.messages[0].text,"Synthetic boundary 2999");
});
