const express = require('express');
const router = express.Router();
const { protect } = require('../middleware/auth');
const User = require('../models/user');
const Course = require('../models/course');
router.get('/stats', protect, async (req,res) => {
  try {
    const { role,id:uid,organizationId } = req.user;
    let stats={};
    if (role==='learner') {
      const enrolled=await Course.countDocuments({'enrollments.userId':uid});
      const completed=await Course.countDocuments({enrollments:{$elemMatch:{userId:uid,completed:true}}});
      stats={enrolledCourses:enrolled,completedCourses:completed,inProgressCourses:enrolled-completed,certificatesEarned:completed,progressPercentage:enrolled>0?Math.round(completed/enrolled*100):0,recentActivity:[]};
    } else if (role==='trainer') {
      const created=await Course.countDocuments({createdBy:uid});
      const courses=await Course.find({createdBy:uid});
      let learners=0,enr=0,comp=0;
      courses.forEach(c=>{ learners+=c.enrollments.length; enr+=c.enrollments.length; comp+=c.enrollments.filter(e=>e.completed).length; });
      stats={coursesCreated:created,totalLearners:learners,pendingAssessments:0,avgCompletionRate:enr>0?Math.round(comp/enr*100):0,recentActivity:[]};
    } else {
      const f=organizationId?{organizationId}:{};
      const totalUsers=await User.countDocuments(f);
      const [learners,trainers,admins,superAdmins]=await Promise.all([User.countDocuments({...f,role:'learner'}),User.countDocuments({...f,role:'trainer'}),User.countDocuments({...f,role:'admin'}),User.countDocuments({role:'super_admin'})]);
      const totalCourses=await Course.countDocuments(f);
      const courses=await Course.find(f);
      let enr=0,comp=0;
      courses.forEach(c=>{ enr+=c.enrollments.length; comp+=c.enrollments.filter(e=>e.completed).length; });
      stats={totalUsers,usersByRole:{learners,trainers,admins,superAdmins},activeCourses:totalCourses,totalCourses,totalEnrollments:enr,completionRate:enr>0?Math.round(comp/enr*100):0,totalOrganizations:1,systemHealth:{status:'healthy',uptime:'99.9%'},recentEnrollments:[]};
    }
    res.json({success:true,data:stats});
  } catch(e){ console.error(e); res.status(500).json({success:false,message:'Server Error'}); }
});
module.exports = router;
