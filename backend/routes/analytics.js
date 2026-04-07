const express = require('express');
const router = express.Router();
const Course = require('../models/course');
const User = require('../models/user');
const { protect, authorize } = require('../middleware/auth');
router.get('/learner', protect, authorize('learner'), async (req,res) => {
  try {
    const uid=req.user.id;
    const courses=await Course.find({'enrollments.userId':uid});
    let tq=0,pq=0,ta=0,pa=0,tqs=0,tas=0,comp=0,prog=0;
    const courseAnalytics=courses.map(c=>{
      const e=c.enrollments.find(e=>e.userId.toString()===uid); if(!e) return null;
      const cq=e.quizResults.length,cpq=e.quizResults.filter(q=>q.isPassed).length;
      const ca=e.assessmentResults.length,cpa=e.assessmentResults.filter(a=>a.isPassed).length;
      const qscores=e.quizResults.map(q=>q.bestScore||0),aqavg=qscores.length>0?qscores.reduce((a,b)=>a+b,0)/qscores.length:0;
      const ascores=e.assessmentResults.filter(a=>a.score!==undefined).map(a=>a.score),asavg=ascores.length>0?ascores.reduce((a,b)=>a+b,0)/ascores.length:0;
      tq+=cq;pq+=cpq;ta+=ca;pa+=cpa;tqs+=aqavg*cq;tas+=asavg*ca;prog+=e.progress||0;if(e.completed)comp++;
      return {courseId:c._id,courseTitle:c.title,progress:e.progress||0,completed:e.completed||false,enrolledAt:e.enrolledAt,deadline:e.deadline,isMandatory:e.isMandatory,quizzes:{total:cq,passed:cpq,averageScore:Math.round(aqavg*100)/100},assessments:{total:ca,passed:cpa,averageScore:Math.round(asavg*100)/100}};
    }).filter(Boolean);
    res.json({success:true,data:{overall:{totalCourses:courses.length,completedCourses:comp,inProgressCourses:courses.length-comp,averageProgress:courses.length>0?Math.round(prog/courses.length):0,quizzes:{total:tq,passed:pq,averageScore:tq>0?Math.round(tqs/tq*100)/100:0},assessments:{total:ta,passed:pa,averageScore:ta>0?Math.round(tas/ta*100)/100:0}},courses:courseAnalytics}});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});
router.get('/trainer', protect, authorize('trainer'), async (req,res) => {
  try {
    const courses=await Course.find({createdBy:req.user.id}).populate('enrollments.userId','name email');
    let enr=0,comp=0,qscores=[],ascores=[],pending=0,appeals=0;
    const ca=courses.map(c=>{
      const e=c.enrollments.length,cm=c.enrollments.filter(x=>x.completed).length;
      let cqs=[],cas=[],cp=0,capp=0;
      c.enrollments.forEach(en=>{
        en.quizResults.forEach(q=>{ if(q.bestScore!==undefined){cqs.push(q.bestScore);qscores.push(q.bestScore);} if(q.appeal?.status==='pending'){capp++;appeals++;} });
        en.assessmentResults.forEach(a=>{ if(a.score!==undefined){cas.push(a.score);ascores.push(a.score);} if(a.status==='submitted'){cp++;pending++;} if(a.appeal?.status==='pending'){capp++;appeals++;} });
      });
      enr+=e;comp+=cm;
      return {courseId:c._id,courseTitle:c.title,status:c.status,enrollments:e,completions:cm,completionRate:e>0?Math.round(cm/e*100):0,averageQuizScore:cqs.length>0?Math.round(cqs.reduce((a,b)=>a+b,0)/cqs.length*100)/100:0,averageAssessmentScore:cas.length>0?Math.round(cas.reduce((a,b)=>a+b,0)/cas.length*100)/100:0,pendingSubmissions:cp,pendingAppeals:capp};
    });
    res.json({success:true,data:{overall:{totalCourses:courses.length,publishedCourses:courses.filter(c=>c.status==='published').length,totalEnrollments:enr,totalCompletions:comp,overallCompletionRate:enr>0?Math.round(comp/enr*100):0,averageQuizScore:qscores.length>0?Math.round(qscores.reduce((a,b)=>a+b,0)/qscores.length*100)/100:0,averageAssessmentScore:ascores.length>0?Math.round(ascores.reduce((a,b)=>a+b,0)/ascores.length*100)/100:0,pendingSubmissions:pending,pendingAppeals:appeals},courses:ca}});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});
router.get('/admin', protect, authorize('admin','super_admin'), async (req,res) => {
  try {
    const courses=await Course.find(req.query.courseId?{_id:req.query.courseId}:{}).populate('createdBy','name email').populate('enrollments.userId','name email');
    const users=await User.find().select('-password');
    const userStats={total:users.length,byRole:{learners:users.filter(u=>u.role==='learner').length,trainers:users.filter(u=>u.role==='trainer').length,admins:users.filter(u=>u.role==='admin').length,superAdmins:users.filter(u=>u.role==='super_admin').length},active:users.filter(u=>u.isActive).length,inactive:users.filter(u=>!u.isActive).length};
    let enr=0,comp=0,qsc=[],asc=[];
    const cd=courses.map(c=>{
      const e=c.enrollments.length,cm=c.enrollments.filter(x=>x.completed).length;
      let cqs=[],cas=[];
      c.enrollments.forEach(en=>{ en.quizResults.forEach(q=>{ if(q.bestScore!==undefined){cqs.push(q.bestScore);qsc.push(q.bestScore);} }); en.assessmentResults.forEach(a=>{ if(a.score!==undefined){cas.push(a.score);asc.push(a.score);} }); });
      enr+=e;comp+=cm;
      return {courseId:c._id,courseTitle:c.title,createdBy:c.createdBy?.name||'Unknown',status:c.status,enrollments:e,completions:cm,completionRate:e>0?Math.round(cm/e*100):0,averageQuizScore:cqs.length>0?Math.round(cqs.reduce((a,b)=>a+b,0)/cqs.length*100)/100:0,averageAssessmentScore:cas.length>0?Math.round(cas.reduce((a,b)=>a+b,0)/cas.length*100)/100:0};
    });
    res.json({success:true,data:{users:userStats,courses:{total:courses.length,byStatus:{draft:courses.filter(c=>c.status==='draft').length,published:courses.filter(c=>c.status==='published').length,archived:courses.filter(c=>c.status==='archived').length},totalEnrollments:enr,totalCompletions:comp,overallCompletionRate:enr>0?Math.round(comp/enr*100):0,averageQuizScore:qsc.length>0?Math.round(qsc.reduce((a,b)=>a+b,0)/qsc.length*100)/100:0,averageAssessmentScore:asc.length>0?Math.round(asc.reduce((a,b)=>a+b,0)/asc.length*100)/100:0},courseDetails:cd}});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});
module.exports = router;
