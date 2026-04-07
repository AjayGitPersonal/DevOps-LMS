const cron = require('node-cron');
const Course = require('../models/course');
const { createNotification } = require('../routes/notifications');
const checkDeadlines = async () => {
  try {
    const now = new Date();
    const courses = await Course.find({ 'enrollments.deadline':{ $exists:true, $ne:null } });
    let sent = 0;
    for (const course of courses) {
      let mod = false;
      for (const e of course.enrollments) {
        if (!e.deadline || e.completed || e.progress>=100) continue;
        const days = Math.ceil((new Date(e.deadline)-now)/(1000*60*60*24));
        if (!e.remindersSent) e.remindersSent=[];
        let type = null;
        if (days<=3&&days>1&&!e.remindersSent.includes('3day')) type='3day';
        else if (days<=1&&days>=0&&!e.remindersSent.includes('1day')) type='1day';
        if (type) {
          const daysText=days<=1?'tomorrow':`in ${days} days`;
          await createNotification(e.userId,'deadline',`${type==='1day'?'URGENT: ':''}Course deadline ${daysText}`,`"${course.title}" is due ${daysText}.`,`/courses/${course._id}`,{ courseName:course.title, deadline:e.deadline });
          e.remindersSent.push(type); sent++; mod=true;
        }
      }
      if (mod) await course.save();
    }
    if (sent>0) console.log(`[Scheduler] ${sent} reminders sent`);
  } catch(e){ console.error('[Scheduler]',e.message); }
};
cron.schedule('0 * * * *', checkDeadlines);
setTimeout(checkDeadlines, 5000);
console.log('[Scheduler] ✅ Initialized');
module.exports = { checkDeadlines };
