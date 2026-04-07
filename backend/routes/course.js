const express = require('express');
const router = express.Router();
const Course = require('../models/course');
const User = require('../models/user');
const Certificate = require('../models/certificate');
const crypto = require('crypto');
const { protect, authorize } = require('../middleware/auth');
const { sendNotificationEmail } = require('../utils/emailService');

router.get('/', protect, async (req,res) => {
  try {
    const { status,category,search } = req.query;
    let q={};
    if (status) q.status=status;
    if (req.user.role==='learner') q.status='published';
    if (category) q.category=category;
    if (search) q.title={$regex:search,$options:'i'};
    if (req.user.role==='trainer') q.createdBy=req.user.id;
    const courses=await Course.find(q).populate('createdBy','name email').populate('enrollments.userId','name email').sort({createdAt:-1});
    const data=courses.map(c=>{
      const obj=c.toObject();
      obj.enrolledCount=c.enrollments.length; obj.totalModules=c.modules.length;
      const enroll=c.enrollments.find(e=>e.userId?._id?.toString()===req.user.id||e.userId?.toString()===req.user.id);
      obj.isEnrolled=!!enroll; obj.progress=enroll?enroll.progress:0; obj.deadline=enroll?enroll.deadline:null; obj.isMandatory=enroll?enroll.isMandatory:false;
      const canSee=obj.isEnrolled||['admin','super_admin'].includes(req.user.role)||c.createdBy?._id?.toString()===req.user.id||c.createdBy?.toString()===req.user.id;
      if (!canSee&&obj.modules) obj.modules=obj.modules.map(m=>({...m,lessons:(m.lessons||[]).map(l=>{ const x={...l}; if(x.type==='quiz') delete x.questions; else delete x.content; return x; })}));
      if (!['trainer','admin','super_admin'].includes(req.user.role)) delete obj.enrollments;
      return obj;
    });
    res.json({success:true,data});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.get('/enrolled', protect, async (req,res) => {
  try {
    const { completedOnly } = req.query;
    const courses=await Course.find({'enrollments.userId':req.user.id}).populate('createdBy','name');
    let data=courses.map(c=>{
      const obj=c.toObject();
      const e=c.enrollments.find(e=>e.userId.toString()===req.user.id);
      obj.progress=e?e.progress:0; obj.completed=e?e.completed:false; obj.enrolledAt=e?e.enrolledAt:null; obj.totalModules=c.modules.length;
      delete obj.enrollments; return obj;
    });
    if (completedOnly==='true') data=data.filter(c=>(c.completed||c.progress===100)&&c.certificateEnabled!==false);
    res.json({success:true,data});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.get('/appeals/manage', protect, authorize('trainer','admin','super_admin'), async (req,res) => {
  try {
    const q=req.user.role==='trainer'?{createdBy:req.user.id}:{};
    const courses=await Course.find(q).populate('enrollments.userId','name email');
    const appeals=[];
    courses.forEach(c=>{ c.enrollments.forEach(e=>{ e.quizResults.forEach(qr=>{ if(qr.appeal&&qr.appeal.status!=='none') appeals.push({courseId:c._id,courseTitle:c.title,userId:e.userId._id,userName:e.userId.name,userEmail:e.userId.email,lessonId:qr.lessonId,appeal:qr.appeal,bestScore:qr.bestScore,attempts:qr.attempts.length,type:'quiz'}); }); e.assessmentResults?.forEach(ar=>{ if(ar.appeal&&ar.appeal.status!=='none') appeals.push({courseId:c._id,courseTitle:c.title,userId:e.userId._id,userName:e.userId.name,userEmail:e.userId.email,lessonId:ar.lessonId,appeal:ar.appeal,score:ar.score,submissionFile:ar.submissionFile,type:'assessment'}); }); }); });
    res.json({success:true,data:appeals});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.get('/appeals/my', protect, authorize('learner'), async (req,res) => {
  try {
    const courses=await Course.find({'enrollments.userId':req.user.id});
    const appeals=[];
    courses.forEach(c=>{ const e=c.enrollments.find(e=>e.userId.toString()===req.user.id); if(!e) return; e.quizResults.forEach(qr=>{ if(qr.appeal&&qr.appeal.status!=='none') appeals.push({courseId:c._id,courseTitle:c.title,lessonId:qr.lessonId,appeal:qr.appeal,bestScore:qr.bestScore,attempts:qr.attempts?.length||0,type:'quiz'}); }); e.assessmentResults.forEach(ar=>{ if(ar.appeal&&ar.appeal.status!=='none') appeals.push({courseId:c._id,courseTitle:c.title,lessonId:ar.lessonId,appeal:ar.appeal,score:ar.score,type:'assessment'}); }); });
    res.json({success:true,data:appeals});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.get('/assessments/manage', protect, authorize('trainer','admin','super_admin'), async (req,res) => {
  try {
    const courses=await Course.find(req.user.role==='trainer'?{createdBy:req.user.id}:{}).populate('enrollments.userId','name email');
    const all=[];
    courses.forEach(c=>{ c.enrollments.forEach(e=>{ e.assessmentResults.forEach(r=>{ all.push({courseId:c._id,courseTitle:c.title,userId:e.userId._id,userName:e.userId.name,userEmail:e.userId.email,lessonId:r.lessonId,submissionFile:r.submissionFile,score:r.score,status:r.status,feedback:r.feedback,date:r.submissionDate||r.date,appeal:r.appeal}); }); }); });
    all.sort((a,b)=>new Date(b.date)-new Date(a.date));
    res.json({success:true,data:all});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.get('/assessments/my', protect, authorize('learner'), async (req,res) => {
  try {
    const courses=await Course.find({'enrollments.userId':req.user.id});
    const all=[];
    courses.forEach(c=>{ const e=c.enrollments.find(e=>e.userId.toString()===req.user.id); if(e?.assessmentResults) e.assessmentResults.forEach(r=>{ all.push({courseId:c._id,courseTitle:c.title,lessonId:r.lessonId,submissionFile:r.submissionFile,score:r.score,status:r.status,feedback:r.feedback,date:r.submissionDate||r.date,appeal:r.appeal}); }); });
    all.sort((a,b)=>new Date(b.date)-new Date(a.date));
    res.json({success:true,data:all});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.get('/:id', protect, async (req,res) => {
  try {
    const c=await Course.findById(req.params.id).populate('createdBy','name email');
    if (!c) return res.status(404).json({success:false,message:'Course not found'});
    const obj=c.toObject();
    const e=c.enrollments.find(e=>e.userId.toString()===req.user.id);
    obj.isEnrolled=!!e; obj.progress=e?e.progress:0; obj.completedLessons=e?e.completedLessons:[]; obj.quizResults=e?e.quizResults:[]; obj.assessmentResults=e?e.assessmentResults:[]; obj.deadline=e?e.deadline:null; obj.isMandatory=e?e.isMandatory:false;
    const canSee=obj.isEnrolled||['admin','super_admin'].includes(req.user.role)||c.createdBy?._id?.toString()===req.user.id||c.createdBy?.toString()===req.user.id;
    if (!canSee&&obj.modules) obj.modules=obj.modules.map(m=>({...m,lessons:(m.lessons||[]).map(l=>{ const x={...l}; if(x.type==='quiz') delete x.questions; else delete x.content; return x; })}));
    res.json({success:true,data:obj});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.post('/', protect, authorize('trainer','admin','super_admin'), async (req,res) => {
  try {
    req.body.createdBy=req.user.id; req.body.organizationId=req.user.organizationId;
    if (req.body.modules&&Array.isArray(req.body.modules)) req.body.modules=req.body.modules.filter(m=>m.title?.trim()).map(m=>({...m,lessons:(m.lessons||[]).filter(l=>l.title?.trim())}));
    const c=await Course.create(req.body);
    res.status(201).json({success:true,data:c});
  } catch(e){ res.status(400).json({success:false,message:e.message}); }
});

router.put('/:id', protect, authorize('trainer','admin','super_admin'), async (req,res) => {
  try {
    let c=await Course.findById(req.params.id); if(!c) return res.status(404).json({success:false,message:'Not found'});
    if (req.user.role==='trainer'&&c.createdBy.toString()!==req.user.id) return res.status(403).json({success:false,message:'Not authorized'});
    c=await Course.findByIdAndUpdate(req.params.id,req.body,{new:true,runValidators:true});
    res.json({success:true,data:c});
  } catch(e){ res.status(400).json({success:false,message:e.message}); }
});

router.put('/:id/publish', protect, authorize('trainer','admin','super_admin'), async (req,res) => {
  try {
    let c=await Course.findById(req.params.id); if(!c) return res.status(404).json({success:false,message:'Not found'});
    if (req.user.role==='trainer'&&c.createdBy.toString()!==req.user.id) return res.status(403).json({success:false,message:'Not authorized'});
    c=await Course.findByIdAndUpdate(req.params.id,{status:'published'},{new:true}).populate('createdBy','name email');
    res.json({success:true,data:c,message:'Course published'});
  } catch(e){ res.status(400).json({success:false,message:e.message}); }
});

router.delete('/:id', protect, authorize('trainer','admin','super_admin'), async (req,res) => {
  try {
    const c=await Course.findById(req.params.id); if(!c) return res.status(404).json({success:false,message:'Not found'});
    if (req.user.role==='trainer'&&c.createdBy.toString()!==req.user.id) return res.status(403).json({success:false,message:'Not authorized'});
    await c.deleteOne(); res.json({success:true,data:{}});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.post('/:id/enroll', protect, authorize('learner'), async (req,res) => {
  try {
    const c=await Course.findById(req.params.id); if(!c) return res.status(404).json({success:false,message:'Not found'});
    if (c.enrollments.find(e=>e.userId.toString()===req.user.id)) return res.status(400).json({success:false,message:'Already enrolled'});
    c.enrollments.push({userId:req.user.id}); await c.save();
    res.json({success:true,message:'Enrolled successfully'});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.post('/:id/manual-enroll', protect, authorize('admin','super_admin'), async (req,res) => {
  try {
    const { userIds,deadline,deadlineDays,isMandatory=true } = req.body;
    if (!userIds||!userIds.length) return res.status(400).json({success:false,message:'Provide user IDs'});
    const c=await Course.findById(req.params.id); if(!c) return res.status(404).json({success:false,message:'Not found'});
    let dl=null;
    if (deadline) dl=new Date(deadline);
    else if (deadlineDays&&deadlineDays>=1) { dl=new Date(); dl.setDate(dl.getDate()+parseInt(deadlineDays)); }
    const results={enrolled:[],alreadyEnrolled:[],failed:[]};
    for (const uid of userIds) {
      try {
        if (c.enrollments.find(e=>e.userId.toString()===uid)) { results.alreadyEnrolled.push(uid); continue; }
        c.enrollments.push({userId:uid,deadline:dl,isMandatory,enrolledBy:req.user.id}); results.enrolled.push(uid);
      } catch(e){ results.failed.push({userId:uid,reason:e.message}); }
    }
    await c.save();
    res.json({success:true,data:results,deadline:dl,message:`Enrolled ${results.enrolled.length}, already enrolled ${results.alreadyEnrolled.length}, failed ${results.failed.length}`});
    const { createNotification } = require('./notifications');
    setImmediate(async()=>{ for(const uid of results.enrolled){ try { await createNotification(uid,'enrollment',`Enrolled in: ${c.title}`,`You have been enrolled in "${c.title}".${dl?` Deadline: ${dl.toLocaleDateString()}.`:''} ${isMandatory?'Mandatory.':''}`,`/courses/${c._id}`); const u=await User.findById(uid); if(u) await sendNotificationEmail(u,'enrollment',{courseName:c.title,deadline:dl,isMandatory}); } catch(e){ console.error(e.message); } } });
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.put('/:id/progress', protect, async (req,res) => {
  try {
    const { lessonId,progress } = req.body;
    const c=await Course.findById(req.params.id); if(!c) return res.status(404).json({success:false,message:'Not found'});
    const e=c.enrollments.find(e=>e.userId.toString()===req.user.id); if(!e) return res.status(400).json({success:false,message:'Not enrolled'});
    if (lessonId&&!e.completedLessons.includes(lessonId)) e.completedLessons.push(lessonId);
    if (progress!==undefined) e.progress=Math.round(progress);
    if (e.progress>=100) { e.completed=true; e.completedAt=new Date(); }
    await c.save(); res.json({success:true,data:e});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.post('/:id/quiz/:lessonId/submit', protect, async (req,res) => {
  try {
    const { answers } = req.body; const lid=req.params.lessonId;
    const c=await Course.findById(req.params.id); if(!c) return res.status(404).json({success:false,message:'Not found'});
    const e=c.enrollments.find(e=>e.userId.toString()===req.user.id); if(!e) return res.status(400).json({success:false,message:'Not enrolled'});
    let tgt; c.modules.some(m=>{ const f=m.lessons.find(l=>l._id.toString()===lid); if(f){tgt=f;return true;} });
    if (!tgt||tgt.type!=='quiz') return res.status(404).json({success:false,message:'Quiz not found'});
    let qr=e.quizResults.find(r=>r.lessonId===lid);
    if (!qr) { e.quizResults.push({lessonId:lid,attempts:[],bestScore:0,isPassed:false}); qr=e.quizResults[e.quizResults.length-1]; }
    let maxA=tgt.maxAttempts||0; if(qr.appeal?.status==='approved') maxA+=3;
    if (maxA>0&&qr.attempts.length>=maxA) return res.status(400).json({success:false,message:'Max attempts reached'});
    let score=0,total=0;
    tgt.questions.forEach((q,i)=>{ total+=q.points||1; if(answers[i]!==undefined&&parseInt(answers[i])===q.correctAnswer) score+=q.points||1; });
    const pct=total>0?Math.round((score/total)*100*100)/100:0;
    const passed=pct>=(tgt.passingPercentage||70);
    qr.attempts.push({score,totalPoints:total,percentage:pct,passed});
    if (pct>qr.bestScore) qr.bestScore=pct;
    if (passed) { qr.isPassed=true; if(!e.completedLessons.includes(lid)) e.completedLessons.push(lid); }
    const total2=c.modules.reduce((a,m)=>a+m.lessons.length,0);
    if (total2>0) e.progress=Math.round(e.completedLessons.length/total2*100);
    if (e.progress>=100) { e.completed=true; e.completedAt=new Date(); }
    await c.save();
    res.json({success:true,data:{passed,score,totalPoints:total,percentage:pct,attemptsLeft:tgt.maxAttempts>0?Math.max(0,tgt.maxAttempts-qr.attempts.length):null,bestScore:qr.bestScore,attempts:qr.attempts.length,isCompleted:e.completed,appealStatus:qr.appeal?.status||'none'}});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.post('/:id/quiz/:lessonId/appeal', protect, authorize('learner'), async (req,res) => {
  try {
    const lid=req.params.lessonId;
    const c=await Course.findById(req.params.id); if(!c) return res.status(404).json({success:false,message:'Not found'});
    const e=c.enrollments.find(e=>e.userId.toString()===req.user.id); if(!e) return res.status(400).json({success:false,message:'Not enrolled'});
    const qr=e.quizResults.find(r=>r.lessonId===lid); if(!qr) return res.status(404).json({success:false,message:'Quiz not found'});
    if (qr.appeal&&qr.appeal.status==='pending') return res.status(400).json({success:false,message:'Appeal already pending'});
    qr.appeal={status:'pending',reason:req.body.reason,date:new Date()};
    await c.save(); res.json({success:true,data:qr.appeal});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.put('/:id/quiz/:lessonId/appeal/:userId', protect, authorize('trainer','admin','super_admin'), async (req,res) => {
  try {
    const { status,comment } = req.body; const { id,lessonId,userId } = req.params;
    const c=await Course.findById(id); if(!c) return res.status(404).json({success:false,message:'Not found'});
    if (req.user.role==='trainer'&&c.createdBy.toString()!==req.user.id) return res.status(403).json({success:false,message:'Unauthorized'});
    const e=c.enrollments.find(e=>e.userId.toString()===userId); if(!e) return res.status(404).json({success:false,message:'Enrollment not found'});
    const qr=e.quizResults.find(r=>r.lessonId===lessonId); if(!qr) return res.status(404).json({success:false,message:'Quiz not found'});
    qr.appeal.status=status; qr.appeal.comment=comment; qr.appeal.reviewedBy=req.user.id; qr.appeal.reviewedAt=new Date();
    await c.save(); res.json({success:true,data:qr.appeal});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.post('/:id/assessment/:lessonId/submit', protect, authorize('learner'), async (req,res) => {
  try {
    const { submissionFile } = req.body; const lid=req.params.lessonId;
    if (!submissionFile) return res.status(400).json({success:false,message:'Provide submission file'});
    const c=await Course.findById(req.params.id); if(!c) return res.status(404).json({success:false,message:'Not found'});
    const e=c.enrollments.find(e=>e.userId.toString()===req.user.id); if(!e) return res.status(400).json({success:false,message:'Not enrolled'});
    let ar=e.assessmentResults.find(r=>r.lessonId===lid);
    if (ar) { if(ar.status!=='approved_for_resubmission') return res.status(400).json({success:false,message:'Already submitted'}); ar.submissionFile=submissionFile; ar.submissionDate=new Date(); ar.status='submitted'; }
    else e.assessmentResults.push({lessonId:lid,submissionFile,status:'submitted'});
    await c.save(); res.json({success:true,message:'Submitted'});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.put('/:id/assessment/:lessonId/grade/:userId', protect, authorize('trainer','admin','super_admin'), async (req,res) => {
  try {
    let { score,feedback } = req.body; const { id,lessonId,userId } = req.params;
    score=parseInt(score); if(isNaN(score)||score<0||score>100) return res.status(400).json({success:false,message:'Invalid score'});
    const c=await Course.findById(id); if(!c) return res.status(404).json({success:false,message:'Not found'});
    if (req.user.role==='trainer'&&c.createdBy.toString()!==req.user.id) return res.status(403).json({success:false,message:'Unauthorized'});
    const e=c.enrollments.find(e=>e.userId.toString()===userId); if(!e) return res.status(404).json({success:false,message:'Enrollment not found'});
    const ar=e.assessmentResults.find(r=>r.lessonId===lessonId); if(!ar) return res.status(404).json({success:false,message:'Submission not found'});
    if (['passed','failed'].includes(ar.status)&&(!ar.appeal||!['approved','pending'].includes(ar.appeal.status))) return res.status(400).json({success:false,message:'Already graded'});
    let tgt=null; c.modules.forEach(m=>{ const l=m.lessons.find(l=>l._id.toString()===lessonId); if(l) tgt=l; });
    const pass=(tgt?.passingPercentage||70);
    const isPassed=score>=pass;
    ar.score=score; ar.feedback=feedback; ar.isPassed=isPassed; ar.status=isPassed?'passed':'failed';
    if (ar.appeal&&['approved','pending'].includes(ar.appeal.status)) { ar.appeal.status='resolved'; ar.appeal.resolvedAt=new Date(); }
    if (isPassed&&!e.completedLessons.includes(lessonId)) {
      e.completedLessons.push(lessonId);
      const tot=c.modules.reduce((a,m)=>a+m.lessons.length,0);
      e.progress=Math.round(e.completedLessons.length/tot*100);
      if (e.progress===100) {
        e.completed=true; e.completedAt=new Date();
        try { const ex=await Certificate.findOne({user:e.userId,course:c._id}); if(!ex) await Certificate.create({certificateId:crypto.randomBytes(8).toString('hex').toUpperCase(),user:e.userId,course:c._id,issueDate:new Date(),grade:score}); } catch(ce){ console.error('Cert error:',ce.message); }
      }
    }
    await c.save(); res.json({success:true,data:ar});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.post('/:id/assessment/:lessonId/appeal', protect, authorize('learner'), async (req,res) => {
  try {
    const lid=req.params.lessonId;
    const c=await Course.findById(req.params.id); if(!c) return res.status(404).json({success:false,message:'Not found'});
    const e=c.enrollments.find(e=>e.userId.toString()===req.user.id); if(!e) return res.status(400).json({success:false,message:'Not enrolled'});
    const ar=e.assessmentResults.find(r=>r.lessonId===lid); if(!ar) return res.status(404).json({success:false,message:'Not found'});
    if (ar.status!=='failed') return res.status(400).json({success:false,message:'Can only appeal failed'});
    if (ar.appeal&&ar.appeal.status==='pending') return res.status(400).json({success:false,message:'Already pending'});
    ar.appeal={status:'pending',reason:req.body.reason,date:new Date()};
    await c.save(); res.json({success:true,data:ar.appeal});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.put('/:id/assessment/:lessonId/appeal/:userId', protect, authorize('trainer','admin','super_admin'), async (req,res) => {
  try {
    const { status,comment } = req.body; const { id,lessonId,userId } = req.params;
    const c=await Course.findById(id); if(!c) return res.status(404).json({success:false,message:'Not found'});
    if (req.user.role==='trainer'&&c.createdBy.toString()!==req.user.id) return res.status(403).json({success:false,message:'Unauthorized'});
    const e=c.enrollments.find(e=>e.userId.toString()===userId); if(!e) return res.status(404).json({success:false,message:'Not found'});
    const ar=e.assessmentResults.find(r=>r.lessonId===lessonId); if(!ar) return res.status(404).json({success:false,message:'Not found'});
    ar.appeal.status=status; ar.appeal.comment=comment; ar.appeal.reviewedBy=req.user.id; ar.appeal.reviewedAt=new Date();
    if (status==='approved') ar.status='approved_for_resubmission';
    await c.save(); res.json({success:true,data:ar.appeal});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

router.delete('/:id/enroll', protect, authorize('learner'), async (req,res) => {
  try {
    const c=await Course.findById(req.params.id); if(!c) return res.status(404).json({success:false,message:'Not found'});
    const idx=c.enrollments.findIndex(e=>e.userId.toString()===req.user.id);
    if (idx===-1) return res.status(400).json({success:false,message:'Not enrolled'});
    const e=c.enrollments[idx];
    if (e.completed||e.progress>=100) return res.status(400).json({success:false,message:'Cannot unenroll from completed course'});
    if (e.isMandatory) return res.status(400).json({success:false,message:'Cannot unenroll from mandatory course'});
    c.enrollments.splice(idx,1); await c.save();
    res.json({success:true,message:'Unenrolled'});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});

module.exports = router;
